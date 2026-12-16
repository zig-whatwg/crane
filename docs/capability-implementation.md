# Capability Implementation Guide

This guide explains how to implement platform capabilities (clipboard, network, storage, etc.) for the Crane browser engine.

## Architecture Overview

Crane uses a **VTable-based capability system** that allows embedders to provide platform-specific implementations:

```
┌─────────────────────────────────────────────────────────────┐
│                    WHATWG Specifications                     │
│                  (URL, Fetch, DOM, etc.)                    │
├─────────────────────────────────────────────────────────────┤
│                   PlatformBackend (Zig)                      │
│  ┌─────────────┬─────────────┬─────────────┬─────────────┐  │
│  │ ClipboardVT │ NetworkVT   │ StorageVT   │ TimerVT     │  │
│  └─────────────┴─────────────┴─────────────┴─────────────┘  │
├─────────────────────────────────────────────────────────────┤
│                  C ABI (extern struct)                       │
├─────────────────────────────────────────────────────────────┤
│                     C/C++ Functions                         │
└─────────────────────────────────────────────────────────────┘
```

## VTable Structure

Each capability is defined as a VTable (virtual function table) - a struct of function pointers:

### Zig Definition

```zig
// src/platform/vtables/clipboard.zig
pub const ClipboardVTable = extern struct {
    // Context pointer passed to all functions
    context: ?*anyopaque,
    
    // Read text from clipboard
    read_text: *const fn (
        context: ?*anyopaque,
        callback: *const fn (text: ?[*:0]const u8, user_data: ?*anyopaque) callconv(.C) void,
        user_data: ?*anyopaque,
    ) callconv(.C) void,
    
    // Write text to clipboard
    write_text: *const fn (
        context: ?*anyopaque,
        text: [*:0]const u8,
        callback: *const fn (success: bool, user_data: ?*anyopaque) callconv(.C) void,
        user_data: ?*anyopaque,
    ) callconv(.C) void,
    
    // Read HTML from clipboard
    read_html: *const fn (
        context: ?*anyopaque,
        callback: *const fn (html: ?[*:0]const u8, user_data: ?*anyopaque) callconv(.C) void,
        user_data: ?*anyopaque,
    ) callconv(.C) void,
    
    // Write HTML to clipboard
    write_html: *const fn (
        context: ?*anyopaque,
        html: [*:0]const u8,
        callback: *const fn (success: bool, user_data: ?*anyopaque) callconv(.C) void,
        user_data: ?*anyopaque,
    ) callconv(.C) void,
};
```

### C Header

```c
// include/crane_platform_backend.h
typedef struct crane_clipboard_vtable_t {
    void* context;
    
    void (*read_text)(
        void* context,
        void (*callback)(const char* text, void* user_data),
        void* user_data
    );
    
    void (*write_text)(
        void* context,
        const char* text,
        void (*callback)(bool success, void* user_data),
        void* user_data
    );
    
    void (*read_html)(
        void* context,
        void (*callback)(const char* html, void* user_data),
        void* user_data
    );
    
    void (*write_html)(
        void* context,
        const char* html,
        void (*callback)(bool success, void* user_data),
        void* user_data
    );
} crane_clipboard_vtable_t;
```

## Implementing in C/C++

### Direct Implementation

```c
// my_clipboard.c
#include "crane_platform_backend.h"
#include <stdlib.h>
#include <string.h>

typedef struct {
    char* current_text;
    char* current_html;
} MyClipboardContext;

static void my_read_text(
    void* context,
    void (*callback)(const char* text, void* user_data),
    void* user_data
) {
    MyClipboardContext* ctx = (MyClipboardContext*)context;
    callback(ctx->current_text, user_data);
}

static void my_write_text(
    void* context,
    const char* text,
    void (*callback)(bool success, void* user_data),
    void* user_data
) {
    MyClipboardContext* ctx = (MyClipboardContext*)context;
    free(ctx->current_text);
    ctx->current_text = strdup(text);
    callback(true, user_data);
}

crane_clipboard_vtable_t* create_my_clipboard() {
    MyClipboardContext* ctx = malloc(sizeof(MyClipboardContext));
    ctx->current_text = NULL;
    ctx->current_html = NULL;
    
    crane_clipboard_vtable_t* vtable = malloc(sizeof(crane_clipboard_vtable_t));
    vtable->context = ctx;
    vtable->read_text = my_read_text;
    vtable->write_text = my_write_text;
    vtable->read_html = my_read_html;
    vtable->write_html = my_write_html;
    
    return vtable;
}
```

## Available Capabilities

| Capability | VTable | Description |
|------------|--------|-------------|
| **Clipboard** | `ClipboardVTable` | Read/write text and HTML |
| **Timer** | `TimerVTable` | setTimeout, setInterval, requestAnimationFrame |
| **Network** | `NetworkVTable` | HTTP/HTTPS requests, WebSocket |
| **Storage** | `StorageVTable` | localStorage, sessionStorage, IndexedDB |
| **FileSystem** | `FileSystemVTable` | OPFS-like file access |
| **Geolocation** | `GeolocationVTable` | GPS/location services |
| **Notification** | `NotificationVTable` | Push and local notifications |
| **UI** | `UIVTable` | Alerts, confirms, prompts, file pickers |
| **Screen** | `ScreenVTable` | Screen dimensions, orientation |
| **Vibration** | `VibrationVTable` | Haptic feedback |
| **Battery** | `BatteryVTable` | Battery status |
| **Bluetooth** | `BluetoothVTable` | Web Bluetooth API |
| **USB** | `USBVTable` | WebUSB API |
| **Serial** | `SerialVTable` | Web Serial API |
| **Media** | `MediaVTable` | Media playback, capture |

## Thread Safety

**Critical**: All VTable callbacks are invoked from the engine's event loop thread. Your implementation must handle thread synchronization:

### C/C++
```c
// Use platform-specific synchronization
#include <pthread.h>

static pthread_mutex_t clipboard_mutex = PTHREAD_MUTEX_INITIALIZER;

static void my_read_text(void* context, ...) {
    pthread_mutex_lock(&clipboard_mutex);
    // Access shared state
    pthread_mutex_unlock(&clipboard_mutex);
}
```

## Error Handling

Errors should be communicated through callback parameters or by returning null/empty values: a
VTable function returns its result code (`CRANE_CLIPBOARD_PERMISSION_DENIED`,
`CRANE_STORAGE_QUOTA_EXCEEDED`, ...) from include/crane_platform_types.h.

## Testing

### Stub Implementation

For testing, use the provided stub implementations:

```zig
// src/platform/stubs/clipboard_stub.zig
pub const ClipboardStub = struct {
    text: ?[]const u8 = null,
    html: ?[]const u8 = null,
    
    pub fn createVTable(self: *ClipboardStub) ClipboardVTable {
        return .{
            .context = self,
            .read_text = readText,
            .write_text = writeText,
            .read_html = readHtml,
            .write_html = writeHtml,
        };
    }
    
    fn readText(context: ?*anyopaque, callback: ..., user_data: ?*anyopaque) callconv(.C) void {
        const self = @ptrCast(*ClipboardStub, @alignCast(@alignOf(ClipboardStub), context));
        if (self.text) |text| {
            callback(text.ptr, user_data);
        } else {
            callback(null, user_data);
        }
    }
    // ...
};
```

## Best Practices

1. **Keep VTable callbacks lightweight** - Offload heavy work to background threads
2. **Handle null contexts** - Always check if context is valid
3. **Free resources properly** - Implement cleanup when platform is destroyed
4. **Use async patterns** - Don't block the callback thread
5. **Log errors** - Use platform logging for debugging
6. **Test with stubs** - Use stub implementations for unit testing
7. **Document permissions** - List required permissions for each capability

## See Also

- [Engine Selection Guide](engine-selection.md)
- [VTable Reference](api/vtables.md)
