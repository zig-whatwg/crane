//! C ABI Exports for PlatformBackend
//!
//! This module provides C-compatible functions for initializing and managing
//! Crane's platform backend from foreign languages (Swift, Kotlin, C#, etc.):
//! the root of libcrane_platform, declared by include/crane_platform.h (until
//! GitHub #519 libwhatwg and include/whatwg.h, every crane_ name a whatwg_
//! one).
//!
//! **TYPE SAFETY NOTE**: All `anyopaque` usage in this file is LEGITIMATE and should
//! NOT be refactored. This is a C ABI export module where:
//! - `?*anyopaque` is required for C-compatible user context pointers
//! - All exported functions use `callconv(.c)` for foreign language interop
//! - VTable pointers use opaque handles for cross-language compatibility
//! See docs/type-safety.md for details.
//!
//! ## Memory Ownership
//!
//! - `crane_platform_create()` allocates a PlatformBackend - caller must call `crane_platform_destroy()`
//! - VTable pointers are NOT owned by PlatformBackend - caller manages their lifetime
//! - All string buffers passed to functions are NOT copied unless documented
//!
//! ## Thread Safety
//!
//! - PlatformBackend itself is thread-safe for reads
//! - Individual capability VTables may have their own thread safety requirements
//! - Check capability-specific documentation
//!
//! ## Swift Usage
//!
//! ```swift
//! // Create platform
//! guard let platform = crane_platform_create() else { fatalError("Failed to create platform") }
//! defer { crane_platform_destroy(platform) }
//!
//! // Check version
//! let version = crane_platform_get_version(platform)
//!
//! // Set capabilities
//! crane_platform_set_clipboard(platform, &clipboardVTable)
//! crane_platform_set_network(platform, &networkVTable)
//!
//! // Check capabilities
//! if crane_platform_has_capability(platform, CRANE_CAP_CLIPBOARD) {
//!     // Clipboard is available
//! }
//! ```
//!
//! ## Kotlin Usage (JNI)
//!
//! ```kotlin
//! val platform = crane_platform_create()
//! try {
//!     crane_platform_set_network(platform, networkVTable)
//!     // ...
//! } finally {
//!     crane_platform_destroy(platform)
//! }
//! ```

const std = @import("std");
const platform_backend = @import("platform_backend.zig");
const vtables = @import("vtables.zig");

const PlatformBackend = platform_backend.PlatformBackend;
const Capability = platform_backend.Capability;

// =============================================================================
// Capability Constants (for C/Swift/Kotlin)
// =============================================================================

/// Capability constants for use in C code
pub export const CRANE_CAP_CLIPBOARD: u8 = @backingInt(Capability.clipboard);
pub export const CRANE_CAP_TIMER: u8 = @backingInt(Capability.timer);
pub export const CRANE_CAP_NETWORK: u8 = @backingInt(Capability.network);
pub export const CRANE_CAP_STORAGE: u8 = @backingInt(Capability.storage);
pub export const CRANE_CAP_LAYOUT: u8 = @backingInt(Capability.layout);
pub export const CRANE_CAP_UI: u8 = @backingInt(Capability.ui);
pub export const CRANE_CAP_SCREEN: u8 = @backingInt(Capability.screen);
pub export const CRANE_CAP_NOTIFICATION: u8 = @backingInt(Capability.notification);
pub export const CRANE_CAP_PUSH: u8 = @backingInt(Capability.push);
pub export const CRANE_CAP_SHARE: u8 = @backingInt(Capability.share);
pub export const CRANE_CAP_FILESYSTEM: u8 = @backingInt(Capability.filesystem);
pub export const CRANE_CAP_GEOLOCATION: u8 = @backingInt(Capability.geolocation);
pub export const CRANE_CAP_BLUETOOTH: u8 = @backingInt(Capability.bluetooth);
pub export const CRANE_CAP_USB: u8 = @backingInt(Capability.usb);
pub export const CRANE_CAP_SERIAL: u8 = @backingInt(Capability.serial);
pub export const CRANE_CAP_HID: u8 = @backingInt(Capability.hid);
pub export const CRANE_CAP_NFC: u8 = @backingInt(Capability.nfc);
pub export const CRANE_CAP_DEVICE_ORIENTATION: u8 = @backingInt(Capability.device_orientation);
pub export const CRANE_CAP_VIBRATION: u8 = @backingInt(Capability.vibration);
pub export const CRANE_CAP_BATTERY: u8 = @backingInt(Capability.battery);
pub export const CRANE_CAP_WAKE_LOCK: u8 = @backingInt(Capability.wake_lock);
pub export const CRANE_CAP_WEBRTC: u8 = @backingInt(Capability.webrtc);
pub export const CRANE_CAP_MEDIA: u8 = @backingInt(Capability.media);
pub export const CRANE_CAP_AUDIO: u8 = @backingInt(Capability.audio);
pub export const CRANE_CAP_SPEECH: u8 = @backingInt(Capability.speech);
pub export const CRANE_CAP_GAMEPAD: u8 = @backingInt(Capability.gamepad);
pub export const CRANE_CAP_SENSOR: u8 = @backingInt(Capability.sensor);
pub export const CRANE_CAP_CREDENTIALS: u8 = @backingInt(Capability.credentials);
pub export const CRANE_CAP_WEBAUTHN: u8 = @backingInt(Capability.webauthn);
pub export const CRANE_CAP_PERMISSIONS: u8 = @backingInt(Capability.permissions);
pub export const CRANE_CAP_PAYMENT: u8 = @backingInt(Capability.payment);

// =============================================================================
// Lifecycle Functions
// =============================================================================

/// Create a new PlatformBackend with default (empty) configuration.
///
/// Returns null on allocation failure.
/// Caller must call `crane_platform_destroy()` to free the backend.
///
/// @return Pointer to PlatformBackend, or null on failure
pub export fn crane_platform_create() callconv(.c) ?*PlatformBackend {
    const allocator = std.heap.c_allocator;
    const backend = allocator.create(PlatformBackend) catch return null;
    backend.* = platform_backend.empty();
    return backend;
}

/// Create a new PlatformBackend with a user context.
///
/// The user_context is passed to all VTable functions as the first argument.
/// This allows embedders to store custom state accessible from callbacks.
///
/// @param user_context Opaque pointer to embedder-specific context
/// @return Pointer to PlatformBackend, or null on failure
pub export fn crane_platform_create_with_context(user_context: ?*anyopaque) callconv(.c) ?*PlatformBackend {
    const allocator = std.heap.c_allocator;
    const backend = allocator.create(PlatformBackend) catch return null;
    backend.* = platform_backend.withContext(user_context orelse return null);
    return backend;
}

/// Destroy a PlatformBackend and free its memory.
///
/// This does NOT free any VTables - those are owned by the embedder.
///
/// @param backend Pointer to PlatformBackend to destroy
pub export fn crane_platform_destroy(backend: ?*PlatformBackend) callconv(.c) void {
    if (backend) |b| {
        std.heap.c_allocator.destroy(b);
    }
}

// =============================================================================
// Version & Info Functions
// =============================================================================

/// Get the ABI version of the PlatformBackend.
///
/// Use this to verify compatibility before using other functions.
///
/// @param backend Pointer to PlatformBackend
/// @return ABI version number
pub export fn crane_platform_get_version(backend: ?*const PlatformBackend) callconv(.c) u32 {
    if (backend) |b| {
        return b.version;
    }
    return 0;
}

/// Get the expected ABI version for this library.
///
/// Compare with `crane_platform_get_version()` to check compatibility.
///
/// @return Expected ABI version number
pub export fn crane_platform_expected_version() callconv(.c) u32 {
    return platform_backend.PLATFORM_BACKEND_VERSION;
}

/// Check if a PlatformBackend is ABI-compatible with this library.
///
/// @param backend Pointer to PlatformBackend
/// @return true if compatible, false otherwise
pub export fn crane_platform_is_compatible(backend: ?*const PlatformBackend) callconv(.c) bool {
    if (backend) |b| {
        return b.isCompatible();
    }
    return false;
}

// =============================================================================
// User Context Functions
// =============================================================================

/// Get the user context from a PlatformBackend.
///
/// @param backend Pointer to PlatformBackend
/// @return User context pointer, or null if not set
pub export fn crane_platform_get_user_context(backend: ?*const PlatformBackend) callconv(.c) ?*anyopaque {
    if (backend) |b| {
        return b.user_context;
    }
    return null;
}

/// Set the user context on a PlatformBackend.
///
/// @param backend Pointer to PlatformBackend
/// @param user_context New user context pointer
pub export fn crane_platform_set_user_context(backend: ?*PlatformBackend, user_context: ?*anyopaque) callconv(.c) void {
    if (backend) |b| {
        b.user_context = user_context;
    }
}

// =============================================================================
// Capability Query Functions
// =============================================================================

/// Check if a specific capability is available.
///
/// @param backend Pointer to PlatformBackend
/// @param capability Capability constant (CRANE_CAP_*)
/// @return true if capability is available, false otherwise
pub export fn crane_platform_has_capability(backend: ?*const PlatformBackend, capability: u8) callconv(.c) bool {
    if (backend) |b| {
        if (capability <= @backingInt(Capability.payment)) {
            const cap: Capability = @fromBackingInt(@intCast(capability));
            return b.hasCapability(cap);
        }
    }
    return false;
}

/// Count the number of available capabilities.
///
/// @param backend Pointer to PlatformBackend
/// @return Number of available capabilities
pub export fn crane_platform_capability_count(backend: ?*const PlatformBackend) callconv(.c) u32 {
    if (backend) |b| {
        var count: u32 = 0;
        inline for (@typeInfo(Capability).@"enum".field_values) |field_value| {
            const cap: Capability = @fromBackingInt(@intCast(field_value));
            if (b.hasCapability(cap)) {
                count += 1;
            }
        }
        return count;
    }
    return 0;
}

// =============================================================================
// Capability Setter Functions
// =============================================================================

/// Set the clipboard VTable.
pub export fn crane_platform_set_clipboard(backend: ?*PlatformBackend, vtable: ?*const vtables.ClipboardVTable) callconv(.c) void {
    if (backend) |b| {
        b.clipboard = vtable;
    }
}

/// Set the timer VTable.
pub export fn crane_platform_set_timer(backend: ?*PlatformBackend, vtable: ?*const vtables.TimerVTable) callconv(.c) void {
    if (backend) |b| {
        b.timer = vtable;
    }
}

/// Set the network VTable.
pub export fn crane_platform_set_network(backend: ?*PlatformBackend, vtable: ?*const vtables.NetworkVTable) callconv(.c) void {
    if (backend) |b| {
        b.network = vtable;
    }
}

/// Set the storage VTable.
pub export fn crane_platform_set_storage(backend: ?*PlatformBackend, vtable: ?*const vtables.StorageVTable) callconv(.c) void {
    if (backend) |b| {
        b.storage = vtable;
    }
}

/// Set the layout VTable.
pub export fn crane_platform_set_layout(backend: ?*PlatformBackend, vtable: ?*const vtables.LayoutVTable) callconv(.c) void {
    if (backend) |b| {
        b.layout = vtable;
    }
}

/// Set the UI VTable.
pub export fn crane_platform_set_ui(backend: ?*PlatformBackend, vtable: ?*const vtables.UIVTable) callconv(.c) void {
    if (backend) |b| {
        b.ui = vtable;
    }
}

/// Set the screen VTable.
pub export fn crane_platform_set_screen(backend: ?*PlatformBackend, vtable: ?*const vtables.ScreenVTable) callconv(.c) void {
    if (backend) |b| {
        b.screen = vtable;
    }
}

/// Set the notification VTable.
pub export fn crane_platform_set_notification(backend: ?*PlatformBackend, vtable: ?*const vtables.NotificationVTable) callconv(.c) void {
    if (backend) |b| {
        b.notification = vtable;
    }
}

/// Set the push VTable.
pub export fn crane_platform_set_push(backend: ?*PlatformBackend, vtable: ?*const vtables.PushVTable) callconv(.c) void {
    if (backend) |b| {
        b.push = vtable;
    }
}

/// Set the share VTable.
pub export fn crane_platform_set_share(backend: ?*PlatformBackend, vtable: ?*const vtables.ShareVTable) callconv(.c) void {
    if (backend) |b| {
        b.share = vtable;
    }
}

/// Set the filesystem VTable.
pub export fn crane_platform_set_filesystem(backend: ?*PlatformBackend, vtable: ?*const vtables.FileSystemVTable) callconv(.c) void {
    if (backend) |b| {
        b.filesystem = vtable;
    }
}

/// Set the geolocation VTable.
pub export fn crane_platform_set_geolocation(backend: ?*PlatformBackend, vtable: ?*const vtables.GeolocationVTable) callconv(.c) void {
    if (backend) |b| {
        b.geolocation = vtable;
    }
}

/// Set the bluetooth VTable.
pub export fn crane_platform_set_bluetooth(backend: ?*PlatformBackend, vtable: ?*const vtables.BluetoothVTable) callconv(.c) void {
    if (backend) |b| {
        b.bluetooth = vtable;
    }
}

/// Set the USB VTable.
pub export fn crane_platform_set_usb(backend: ?*PlatformBackend, vtable: ?*const vtables.USBVTable) callconv(.c) void {
    if (backend) |b| {
        b.usb = vtable;
    }
}

/// Set the serial VTable.
pub export fn crane_platform_set_serial(backend: ?*PlatformBackend, vtable: ?*const vtables.SerialVTable) callconv(.c) void {
    if (backend) |b| {
        b.serial = vtable;
    }
}

/// Set the HID VTable.
pub export fn crane_platform_set_hid(backend: ?*PlatformBackend, vtable: ?*const vtables.HIDVTable) callconv(.c) void {
    if (backend) |b| {
        b.hid = vtable;
    }
}

/// Set the NFC VTable.
pub export fn crane_platform_set_nfc(backend: ?*PlatformBackend, vtable: ?*const vtables.NFCVTable) callconv(.c) void {
    if (backend) |b| {
        b.nfc = vtable;
    }
}

/// Set the device orientation VTable.
pub export fn crane_platform_set_device_orientation(backend: ?*PlatformBackend, vtable: ?*const vtables.DeviceOrientationVTable) callconv(.c) void {
    if (backend) |b| {
        b.device_orientation = vtable;
    }
}

/// Set the vibration VTable.
pub export fn crane_platform_set_vibration(backend: ?*PlatformBackend, vtable: ?*const vtables.VibrationVTable) callconv(.c) void {
    if (backend) |b| {
        b.vibration = vtable;
    }
}

/// Set the battery VTable.
pub export fn crane_platform_set_battery(backend: ?*PlatformBackend, vtable: ?*const vtables.BatteryVTable) callconv(.c) void {
    if (backend) |b| {
        b.battery = vtable;
    }
}

/// Set the wake lock VTable.
pub export fn crane_platform_set_wake_lock(backend: ?*PlatformBackend, vtable: ?*const vtables.WakeLockVTable) callconv(.c) void {
    if (backend) |b| {
        b.wake_lock = vtable;
    }
}

/// Set the WebRTC VTable.
pub export fn crane_platform_set_webrtc(backend: ?*PlatformBackend, vtable: ?*const vtables.WebRTCVTable) callconv(.c) void {
    if (backend) |b| {
        b.webrtc = vtable;
    }
}

/// Set the media VTable.
pub export fn crane_platform_set_media(backend: ?*PlatformBackend, vtable: ?*const vtables.MediaVTable) callconv(.c) void {
    if (backend) |b| {
        b.media = vtable;
    }
}

/// Set the audio VTable.
pub export fn crane_platform_set_audio(backend: ?*PlatformBackend, vtable: ?*const vtables.AudioVTable) callconv(.c) void {
    if (backend) |b| {
        b.audio = vtable;
    }
}

/// Set the speech VTable.
pub export fn crane_platform_set_speech(backend: ?*PlatformBackend, vtable: ?*const vtables.SpeechVTable) callconv(.c) void {
    if (backend) |b| {
        b.speech = vtable;
    }
}

/// Set the gamepad VTable.
pub export fn crane_platform_set_gamepad(backend: ?*PlatformBackend, vtable: ?*const vtables.GamepadVTable) callconv(.c) void {
    if (backend) |b| {
        b.gamepad = vtable;
    }
}

/// Set the sensor VTable.
pub export fn crane_platform_set_sensor(backend: ?*PlatformBackend, vtable: ?*const vtables.SensorVTable) callconv(.c) void {
    if (backend) |b| {
        b.sensor = vtable;
    }
}

/// Set the credentials VTable.
pub export fn crane_platform_set_credentials(backend: ?*PlatformBackend, vtable: ?*const vtables.CredentialsVTable) callconv(.c) void {
    if (backend) |b| {
        b.credentials = vtable;
    }
}

/// Set the WebAuthn VTable.
pub export fn crane_platform_set_webauthn(backend: ?*PlatformBackend, vtable: ?*const vtables.WebAuthnVTable) callconv(.c) void {
    if (backend) |b| {
        b.webauthn = vtable;
    }
}

/// Set the permissions VTable.
pub export fn crane_platform_set_permissions(backend: ?*PlatformBackend, vtable: ?*const vtables.PermissionsVTable) callconv(.c) void {
    if (backend) |b| {
        b.permissions = vtable;
    }
}

/// Set the payment VTable.
pub export fn crane_platform_set_payment(backend: ?*PlatformBackend, vtable: ?*const vtables.PaymentVTable) callconv(.c) void {
    if (backend) |b| {
        b.payment = vtable;
    }
}

// =============================================================================
// Tests
// =============================================================================

test "C ABI exports - create and destroy" {
    const backend = crane_platform_create();
    try std.testing.expect(backend != null);
    crane_platform_destroy(backend);
}

test "C ABI exports - version check" {
    const backend = crane_platform_create();
    defer crane_platform_destroy(backend);

    try std.testing.expectEqual(platform_backend.PLATFORM_BACKEND_VERSION, crane_platform_get_version(backend));
    try std.testing.expectEqual(platform_backend.PLATFORM_BACKEND_VERSION, crane_platform_expected_version());
    try std.testing.expect(crane_platform_is_compatible(backend));
}

test "C ABI exports - user context" {
    const backend = crane_platform_create();
    defer crane_platform_destroy(backend);

    // Initially null
    try std.testing.expectEqual(@as(?*anyopaque, null), crane_platform_get_user_context(backend));

    // Set context
    var ctx: u32 = 42;
    crane_platform_set_user_context(backend, &ctx);
    try std.testing.expectEqual(@as(?*anyopaque, &ctx), crane_platform_get_user_context(backend));
}

test "C ABI exports - capability check" {
    const backend = crane_platform_create();
    defer crane_platform_destroy(backend);

    // Initially no capabilities
    try std.testing.expect(!crane_platform_has_capability(backend, CRANE_CAP_CLIPBOARD));
    try std.testing.expectEqual(@as(u32, 0), crane_platform_capability_count(backend));
}

test "C ABI exports - capability constants match enum" {
    try std.testing.expectEqual(@as(u8, 0), CRANE_CAP_CLIPBOARD);
    try std.testing.expectEqual(@as(u8, 1), CRANE_CAP_TIMER);
    try std.testing.expectEqual(@as(u8, 2), CRANE_CAP_NETWORK);
}
