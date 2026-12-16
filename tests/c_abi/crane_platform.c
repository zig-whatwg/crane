/*
 * The platform backend's C API, from C (GitHub #519): this translation unit
 * is compiled by a C compiler against include/crane_platform.h - beside
 * include/crane.h in the same unit, so the two headers' include guards and
 * names cannot collide - and linked against libcrane_platform's own exports
 * (src/platform/exports.zig). A declaration with no export behind it fails
 * the link, a mismatched one the compile. tests/c_abi/crane_platform_abi.zig
 * calls these and holds the header's capability numbers to the library's.
 */
#include <string.h>

#include "crane.h"
#include "crane_platform.h"

static int32_t no_text(void *user_context, char *buffer, size_t buffer_size) {
    (void)user_context;
    (void)buffer;
    (void)buffer_size;
    return CRANE_CLIPBOARD_EMPTY;
}

/* 0 when a backend made, versioned, given a capability and destroyed through
 * the header answers as the header says; else the step that did not. */
int crane_c_abi_platform_check(void) {
    if (crane_platform_expected_version() == 0) return 1;
    crane_platform_t *platform = crane_platform_create();
    if (platform == NULL) return 2;
    int rc = 0;
    crane_clipboard_vtable_t clipboard;
    memset(&clipboard, 0, sizeof clipboard);
    clipboard.read_text = no_text;
    if (crane_platform_get_version(platform) != crane_platform_expected_version()) {
        rc = 3;
    } else if (!crane_platform_is_compatible(platform)) {
        rc = 4;
    } else if (crane_platform_has_capability(platform, CRANE_CAP_CLIPBOARD) ||
               crane_platform_capability_count(platform) != 0) {
        rc = 5;
    } else {
        crane_platform_set_clipboard(platform, &clipboard);
        if (!crane_platform_has_capability(platform, CRANE_CAP_CLIPBOARD) ||
            crane_platform_capability_count(platform) != 1) {
            rc = 6;
        }
    }
    crane_platform_destroy(platform);
    return rc;
}

/* The header's capability numbers, in the header's order. */
const uint8_t crane_c_abi_capabilities[] = {
    CRANE_CAP_CLIPBOARD,    CRANE_CAP_TIMER,       CRANE_CAP_NETWORK,
    CRANE_CAP_STORAGE,      CRANE_CAP_LAYOUT,      CRANE_CAP_UI,
    CRANE_CAP_SCREEN,       CRANE_CAP_NOTIFICATION, CRANE_CAP_PUSH,
    CRANE_CAP_SHARE,        CRANE_CAP_FILESYSTEM,  CRANE_CAP_GEOLOCATION,
    CRANE_CAP_BLUETOOTH,    CRANE_CAP_USB,         CRANE_CAP_SERIAL,
    CRANE_CAP_HID,          CRANE_CAP_NFC,         CRANE_CAP_DEVICE_ORIENTATION,
    CRANE_CAP_VIBRATION,    CRANE_CAP_BATTERY,     CRANE_CAP_WAKE_LOCK,
    CRANE_CAP_WEBRTC,       CRANE_CAP_MEDIA,       CRANE_CAP_AUDIO,
    CRANE_CAP_SPEECH,       CRANE_CAP_GAMEPAD,     CRANE_CAP_SENSOR,
    CRANE_CAP_CREDENTIALS,  CRANE_CAP_WEBAUTHN,    CRANE_CAP_PERMISSIONS,
    CRANE_CAP_PAYMENT,
};
const size_t crane_c_abi_capability_count = sizeof crane_c_abi_capabilities;
const size_t crane_c_abi_capability_total = CRANE_CAP_COUNT;
