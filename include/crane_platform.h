/**
 * @file crane_platform.h
 * @brief Crane's platform backend C API (libcrane_platform)
 * 
 * The platform backend: a set of capability VTables an embedder (iOS/Swift,
 * Android/Kotlin, ...) fills in, from libcrane_platform. Crane's host API -
 * Browsers, their tabs, script evaluation - is include/crane.h, from
 * libcrane; the two headers can be included together. Until GitHub #519
 * this header was include/whatwg.h, every crane_ name here a whatwg_ one.
 * 
 * ## Quick Start
 * 
 * ```c
 * #include <crane_platform.h>
 * 
 * int main() {
 *     // Create platform backend
 *     crane_platform_t* platform = crane_platform_create();
 *     if (!platform) return 1;
 *     
 *     // Set capabilities
 *     crane_platform_set_clipboard(platform, &my_clipboard_vtable);
 *     crane_platform_set_network(platform, &my_network_vtable);
 *     
 *     // Use platform...
 *     
 *     // Cleanup
 *     crane_platform_destroy(platform);
 *     return 0;
 * }
 * ```
 * 
 * @version 1.0
 * @copyright MIT License
 */

#ifndef CRANE_PLATFORM_H
#define CRANE_PLATFORM_H

#include "crane_platform_types.h"
#include "crane_platform_backend.h"

#ifdef __cplusplus
extern "C" {
#endif

/* ============================================================================
 * Version Information
 * ============================================================================ */

/**
 * @brief Get the expected ABI version for this library.
 * @return ABI version number
 */
uint32_t crane_platform_expected_version(void);

/*
 * No library version string here (GitHub #492): the platform backend's
 * compatibility is its ABI version, above; Crane's own version is
 * libcrane's crane_version() (include/crane.h), build.zig.zon's.
 */

/* ============================================================================
 * Platform Lifecycle
 * ============================================================================ */

/**
 * @brief Create a new PlatformBackend with default configuration.
 * 
 * Creates an empty backend with no capabilities enabled.
 * Caller must call crane_platform_destroy() to free.
 * 
 * @return Pointer to PlatformBackend, or NULL on allocation failure
 */
crane_platform_t* crane_platform_create(void);

/**
 * @brief Create a new PlatformBackend with a user context.
 * 
 * The user_context is passed to all VTable functions as the first argument.
 * This allows embedders to store custom state accessible from callbacks.
 * 
 * @param user_context Opaque pointer to embedder-specific context
 * @return Pointer to PlatformBackend, or NULL on failure
 */
crane_platform_t* crane_platform_create_with_context(void* user_context);

/**
 * @brief Destroy a PlatformBackend and free its memory.
 * 
 * This does NOT free any VTables - those are owned by the embedder.
 * Safe to call with NULL.
 * 
 * @param backend Pointer to PlatformBackend to destroy
 */
void crane_platform_destroy(crane_platform_t* backend);

/* ============================================================================
 * Version & Compatibility
 * ============================================================================ */

/**
 * @brief Get the ABI version of a PlatformBackend.
 * 
 * @param backend Pointer to PlatformBackend
 * @return ABI version number, or 0 if backend is NULL
 */
uint32_t crane_platform_get_version(const crane_platform_t* backend);

/**
 * @brief Check if a PlatformBackend is ABI-compatible.
 * 
 * @param backend Pointer to PlatformBackend
 * @return true if compatible, false otherwise
 */
bool crane_platform_is_compatible(const crane_platform_t* backend);

/* ============================================================================
 * User Context
 * ============================================================================ */

/**
 * @brief Get the user context from a PlatformBackend.
 * 
 * @param backend Pointer to PlatformBackend
 * @return User context pointer, or NULL if not set
 */
void* crane_platform_get_user_context(const crane_platform_t* backend);

/**
 * @brief Set the user context on a PlatformBackend.
 * 
 * @param backend Pointer to PlatformBackend
 * @param user_context New user context pointer
 */
void crane_platform_set_user_context(crane_platform_t* backend, void* user_context);

/* ============================================================================
 * Capability Query
 * ============================================================================ */

/**
 * @brief Check if a specific capability is available.
 * 
 * @param backend Pointer to PlatformBackend
 * @param capability Capability constant (CRANE_CAP_*)
 * @return true if capability is available, false otherwise
 */
bool crane_platform_has_capability(const crane_platform_t* backend, uint8_t capability);

/**
 * @brief Count the number of available capabilities.
 * 
 * @param backend Pointer to PlatformBackend
 * @return Number of available capabilities
 */
uint32_t crane_platform_capability_count(const crane_platform_t* backend);

/* ============================================================================
 * Capability Setters
 * ============================================================================ */

void crane_platform_set_clipboard(crane_platform_t* backend, const crane_clipboard_vtable_t* vtable);
void crane_platform_set_timer(crane_platform_t* backend, const crane_timer_vtable_t* vtable);
void crane_platform_set_network(crane_platform_t* backend, const crane_network_vtable_t* vtable);
void crane_platform_set_storage(crane_platform_t* backend, const crane_storage_vtable_t* vtable);
void crane_platform_set_layout(crane_platform_t* backend, const crane_layout_vtable_t* vtable);
void crane_platform_set_ui(crane_platform_t* backend, const crane_ui_vtable_t* vtable);
void crane_platform_set_screen(crane_platform_t* backend, const crane_screen_vtable_t* vtable);
void crane_platform_set_notification(crane_platform_t* backend, const crane_notification_vtable_t* vtable);
void crane_platform_set_push(crane_platform_t* backend, const crane_push_vtable_t* vtable);
void crane_platform_set_share(crane_platform_t* backend, const crane_share_vtable_t* vtable);
void crane_platform_set_filesystem(crane_platform_t* backend, const crane_filesystem_vtable_t* vtable);
void crane_platform_set_geolocation(crane_platform_t* backend, const crane_geolocation_vtable_t* vtable);
void crane_platform_set_bluetooth(crane_platform_t* backend, const crane_bluetooth_vtable_t* vtable);
void crane_platform_set_usb(crane_platform_t* backend, const crane_usb_vtable_t* vtable);
void crane_platform_set_serial(crane_platform_t* backend, const crane_serial_vtable_t* vtable);
void crane_platform_set_hid(crane_platform_t* backend, const crane_hid_vtable_t* vtable);
void crane_platform_set_nfc(crane_platform_t* backend, const crane_nfc_vtable_t* vtable);
void crane_platform_set_device_orientation(crane_platform_t* backend, const crane_device_orientation_vtable_t* vtable);
void crane_platform_set_vibration(crane_platform_t* backend, const crane_vibration_vtable_t* vtable);
void crane_platform_set_battery(crane_platform_t* backend, const crane_battery_vtable_t* vtable);
void crane_platform_set_wake_lock(crane_platform_t* backend, const crane_wake_lock_vtable_t* vtable);
void crane_platform_set_webrtc(crane_platform_t* backend, const crane_webrtc_vtable_t* vtable);
void crane_platform_set_media(crane_platform_t* backend, const crane_media_vtable_t* vtable);
void crane_platform_set_audio(crane_platform_t* backend, const crane_audio_vtable_t* vtable);
void crane_platform_set_speech(crane_platform_t* backend, const crane_speech_vtable_t* vtable);
void crane_platform_set_gamepad(crane_platform_t* backend, const crane_gamepad_vtable_t* vtable);
void crane_platform_set_sensor(crane_platform_t* backend, const crane_sensor_vtable_t* vtable);
void crane_platform_set_credentials(crane_platform_t* backend, const crane_credentials_vtable_t* vtable);
void crane_platform_set_webauthn(crane_platform_t* backend, const crane_webauthn_vtable_t* vtable);
void crane_platform_set_permissions(crane_platform_t* backend, const crane_permissions_vtable_t* vtable);
void crane_platform_set_payment(crane_platform_t* backend, const crane_payment_vtable_t* vtable);

/*
 * No context, evaluation, event loop or free calls here (GitHub #519): this
 * header declared whatwg_context_create, _destroy, _evaluate,
 * _run_event_loop, _step_event_loop and whatwg_free, and no library ever
 * exported them. include/crane.h's Browsers and tabs do that work:
 * crane_browser_create, crane_tab_create, crane_tab_evaluate with
 * crane_evaluate_result_free - and each Browser runs its own event loop on a
 * thread of its own, so there is none to step.
 */

#ifdef __cplusplus
}
#endif

#endif /* CRANE_PLATFORM_H */
