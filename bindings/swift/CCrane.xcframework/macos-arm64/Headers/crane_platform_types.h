/**
 * @file crane_platform_types.h
 * @brief Common type definitions for Crane's platform backend (include/crane_platform.h)
 * 
 * This header defines the fundamental types used throughout the platform backend C API.
 * It provides cross-platform type definitions and common constants.
 */

#ifndef CRANE_PLATFORM_TYPES_H
#define CRANE_PLATFORM_TYPES_H

#include <stdint.h>
#include <stddef.h>

#ifdef __cplusplus
extern "C" {
#endif

/* ============================================================================
 * Boolean Type (C89 Compatible)
 * ============================================================================ */

/**
 * @brief Boolean type for C89 compatibility.
 * 
 * In C99+, this maps to _Bool via stdbool.h.
 * In C89, we use int for maximum compatibility.
 */
#if defined(__cplusplus)
    /* C++ has native bool */
#elif defined(__STDC_VERSION__) && __STDC_VERSION__ >= 199901L
    #include <stdbool.h>
#else
    /* C89 fallback */
    #ifndef __bool_true_false_are_defined
        typedef int bool;
        #define true 1
        #define false 0
        #define __bool_true_false_are_defined 1
    #endif
#endif

/* ============================================================================
 * Platform Backend
 * ============================================================================ */

/**
 * @brief Opaque handle to a PlatformBackend instance.
 * 
 * The PlatformBackend is the central orchestration point for all platform
 * capabilities. Embedders create a backend, configure capabilities via VTables,
 * and pass it to the browser engine.
 */
typedef struct crane_platform crane_platform_t;

/* ============================================================================
 * Capability Constants
 * ============================================================================ */

#define CRANE_CAP_CLIPBOARD            0
#define CRANE_CAP_TIMER                1
#define CRANE_CAP_NETWORK              2
#define CRANE_CAP_STORAGE              3
#define CRANE_CAP_LAYOUT               4
#define CRANE_CAP_UI                   5
#define CRANE_CAP_SCREEN               6
#define CRANE_CAP_NOTIFICATION         7
#define CRANE_CAP_PUSH                 8
#define CRANE_CAP_SHARE                9
#define CRANE_CAP_FILESYSTEM           10
#define CRANE_CAP_GEOLOCATION          11
#define CRANE_CAP_BLUETOOTH            12
#define CRANE_CAP_USB                  13
#define CRANE_CAP_SERIAL               14
#define CRANE_CAP_HID                  15
#define CRANE_CAP_NFC                  16
#define CRANE_CAP_DEVICE_ORIENTATION   17
#define CRANE_CAP_VIBRATION            18
#define CRANE_CAP_BATTERY              19
#define CRANE_CAP_WAKE_LOCK            20
#define CRANE_CAP_WEBRTC               21
#define CRANE_CAP_MEDIA                22
#define CRANE_CAP_AUDIO                23
#define CRANE_CAP_SPEECH               24
#define CRANE_CAP_GAMEPAD              25
#define CRANE_CAP_SENSOR               26
#define CRANE_CAP_CREDENTIALS          27
#define CRANE_CAP_WEBAUTHN             28
#define CRANE_CAP_PERMISSIONS          29
#define CRANE_CAP_PAYMENT              30

/** @brief Total number of capabilities */
#define CRANE_CAP_COUNT                31

/* ============================================================================
 * Common Result Types
 * ============================================================================ */

/**
 * @brief Clipboard operation result codes.
 */
typedef enum {
    CRANE_CLIPBOARD_SUCCESS = 0,
    CRANE_CLIPBOARD_PERMISSION_DENIED = -1,
    CRANE_CLIPBOARD_NOT_AVAILABLE = -2,
    CRANE_CLIPBOARD_EMPTY = -3,
    CRANE_CLIPBOARD_ERROR = -99
} crane_clipboard_result_t;

/**
 * @brief Storage operation result codes.
 */
typedef enum {
    CRANE_STORAGE_SUCCESS = 0,
    CRANE_STORAGE_NOT_FOUND = -1,
    CRANE_STORAGE_QUOTA_EXCEEDED = -2,
    CRANE_STORAGE_PERMISSION_DENIED = -3,
    CRANE_STORAGE_ERROR = -99
} crane_storage_result_t;

/**
 * @brief Notification permission states.
 */
typedef enum {
    CRANE_NOTIFICATION_DEFAULT = 0,
    CRANE_NOTIFICATION_GRANTED = 1,
    CRANE_NOTIFICATION_DENIED = 2
} crane_notification_permission_t;

/**
 * @brief Geolocation error codes.
 */
typedef enum {
    CRANE_GEO_SUCCESS = 0,
    CRANE_GEO_PERMISSION_DENIED = 1,
    CRANE_GEO_POSITION_UNAVAILABLE = 2,
    CRANE_GEO_TIMEOUT = 3
} crane_geolocation_error_t;

/**
 * @brief File system operation result codes.
 */
typedef enum {
    CRANE_FS_SUCCESS = 0,
    CRANE_FS_NOT_FOUND = -1,
    CRANE_FS_PERMISSION_DENIED = -2,
    CRANE_FS_INVALID_NAME = -3,
    CRANE_FS_QUOTA_EXCEEDED = -4,
    CRANE_FS_ERROR = -99
} crane_filesystem_result_t;

/**
 * @brief Network operation result codes.
 */
typedef enum {
    CRANE_NETWORK_SUCCESS = 0,
    CRANE_NETWORK_ERROR = -1,
    CRANE_NETWORK_TIMEOUT = -2,
    CRANE_NETWORK_ABORT = -3,
    CRANE_NETWORK_OFFLINE = -4
} crane_network_result_t;

/* ============================================================================
 * Common Structs
 * ============================================================================ */

/**
 * @brief DOMRect structure for layout measurements.
 */
typedef struct {
    double x;
    double y;
    double width;
    double height;
} crane_dom_rect_t;

/**
 * @brief Geolocation position structure.
 */
typedef struct {
    double latitude;
    double longitude;
    double altitude;
    double accuracy;
    double altitude_accuracy;
    double heading;
    double speed;
    int64_t timestamp;
} crane_geolocation_position_t;

/* ============================================================================
 * VTable Type Declarations (opaque)
 * 
 * These are forward declarations for the VTable types.
 * Full definitions are in crane_platform_backend.h.
 * ============================================================================ */

typedef struct crane_clipboard_vtable crane_clipboard_vtable_t;
typedef struct crane_timer_vtable crane_timer_vtable_t;
typedef struct crane_network_vtable crane_network_vtable_t;
typedef struct crane_storage_vtable crane_storage_vtable_t;
typedef struct crane_layout_vtable crane_layout_vtable_t;
typedef struct crane_ui_vtable crane_ui_vtable_t;
typedef struct crane_screen_vtable crane_screen_vtable_t;
typedef struct crane_notification_vtable crane_notification_vtable_t;
typedef struct crane_push_vtable crane_push_vtable_t;
typedef struct crane_share_vtable crane_share_vtable_t;
typedef struct crane_filesystem_vtable crane_filesystem_vtable_t;
typedef struct crane_geolocation_vtable crane_geolocation_vtable_t;
typedef struct crane_bluetooth_vtable crane_bluetooth_vtable_t;
typedef struct crane_usb_vtable crane_usb_vtable_t;
typedef struct crane_serial_vtable crane_serial_vtable_t;
typedef struct crane_hid_vtable crane_hid_vtable_t;
typedef struct crane_nfc_vtable crane_nfc_vtable_t;
typedef struct crane_device_orientation_vtable crane_device_orientation_vtable_t;
typedef struct crane_vibration_vtable crane_vibration_vtable_t;
typedef struct crane_battery_vtable crane_battery_vtable_t;
typedef struct crane_wake_lock_vtable crane_wake_lock_vtable_t;
typedef struct crane_webrtc_vtable crane_webrtc_vtable_t;
typedef struct crane_media_vtable crane_media_vtable_t;
typedef struct crane_audio_vtable crane_audio_vtable_t;
typedef struct crane_speech_vtable crane_speech_vtable_t;
typedef struct crane_gamepad_vtable crane_gamepad_vtable_t;
typedef struct crane_sensor_vtable crane_sensor_vtable_t;
typedef struct crane_credentials_vtable crane_credentials_vtable_t;
typedef struct crane_webauthn_vtable crane_webauthn_vtable_t;
typedef struct crane_permissions_vtable crane_permissions_vtable_t;
typedef struct crane_payment_vtable crane_payment_vtable_t;

#ifdef __cplusplus
}
#endif

#endif /* CRANE_PLATFORM_TYPES_H */
