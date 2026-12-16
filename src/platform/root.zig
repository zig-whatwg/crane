//! Platform Abstraction Layer
//!
//! Provides platform-specific backend implementations for:
//! - Timer management (setTimeout, setInterval)
//! - Layout engine integration (for CSSOM View properties)
//! - Clipboard access (copy, cut, paste)
//! - Notifications (Notifications API)
//! - Push messaging (Push API)
//!
//! These backends are designed to be replaceable by embedders.
//!
//! The unified PlatformBackend, its C VTables and their adapters went with
//! the old C ABI (docs/platform-protocol-recipes.md step 15, GitHub #519).

// === Legacy Backends (For Backward Compatibility) ===
pub const timer_backend = @import("timer_backend.zig");
pub const layout_backend = @import("layout_backend.zig");
pub const clipboard_backend = @import("clipboard_backend.zig");
pub const notification_backend = @import("notification_backend.zig");
pub const push_backend = @import("push_backend.zig");

// Re-export commonly used types
pub const TimerBackend = timer_backend.TimerBackend;
pub const RealTimerBackend = timer_backend.RealTimerBackend;
pub const MockTimerBackend = timer_backend.MockTimerBackend;

pub const LayoutBackend = layout_backend.LayoutBackend;
pub const StubLayoutBackend = layout_backend.StubLayoutBackend;
pub const DOMRect = layout_backend.DOMRect;
pub const DOMRectList = layout_backend.DOMRectList;

pub const ClipboardBackend = clipboard_backend.ClipboardBackend;
pub const StubClipboardBackend = clipboard_backend.StubClipboardBackend;
pub const DeniedClipboardBackend = clipboard_backend.DeniedClipboardBackend;
pub const ClipboardFormat = clipboard_backend.ClipboardFormat;
pub const ClipboardItem = clipboard_backend.ClipboardItem;
pub const ClipboardResult = clipboard_backend.ClipboardResult;

pub const NotificationBackend = notification_backend.NotificationBackend;
pub const StubNotificationBackend = notification_backend.StubNotificationBackend;
pub const DeniedNotificationBackend = notification_backend.DeniedNotificationBackend;

pub const Notification = notification_backend.Notification;
pub const NotificationOptions = notification_backend.NotificationOptions;
pub const NotificationAction = notification_backend.NotificationAction;
pub const NotificationPermission = notification_backend.NotificationPermission;
pub const NotificationDirection = notification_backend.NotificationDirection;
pub const NotificationResult = notification_backend.NotificationResult;
pub const NotificationEventType = notification_backend.NotificationEventType;
pub const NotificationEventCallback = notification_backend.NotificationEventCallback;

pub const PushBackend = push_backend.PushBackend;
pub const StubPushBackend = push_backend.StubPushBackend;
pub const DeniedPushBackend = push_backend.DeniedPushBackend;

pub const PushSubscription = push_backend.PushSubscription;
pub const PushSubscriptionOptions = push_backend.PushSubscriptionOptions;
pub const PushSubscriptionKeys = push_backend.PushSubscriptionKeys;
pub const PushMessageData = push_backend.PushMessageData;
pub const PushPermissionState = push_backend.PushPermissionState;
pub const PushEncryptionKeyName = push_backend.PushEncryptionKeyName;
pub const PushResult = push_backend.PushResult;
