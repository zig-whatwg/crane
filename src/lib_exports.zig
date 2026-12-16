//! Full Browser Runtime Library Exports
//!
//! This module exports C ABI functions for the complete browser runtime,
//! including all WebIDL interfaces, V8 bindings, and browser initialization.
//!
//! ## Purpose
//!
//! Unlike platform/exports.zig which only exports platform VTables for mobile/native
//! integration, this module exports the full browser runtime for use cases that need:
//! - All WebIDL interfaces (Document, Element, Window, etc.)
//! - All WebIDL namespaces (console, CSS, etc.)
//! - V8 JavaScript engine bindings
//! - Browser initialization APIs
//!
//! ## Usage
//!
//! ```c
//! // Initialize the browser runtime
//! WhatwgBrowser* browser = whatwg_browser_create();
//!
//! // Navigate to a URL
//! whatwg_browser_navigate(browser, "https://example.com");
//!
//! // Execute JavaScript
//! const char* result = whatwg_browser_evaluate(browser, "document.title");
//!
//! // Cleanup
//! whatwg_browser_destroy(browser);
//! ```
//!
//! ## Build
//!
//! ```bash
//! zig build lib-full  # Builds libwhatwg_full.a (~60MB with all interfaces)
//! ```

const std = @import("std");
// Crane's version (build.zig.zon's, through build.zig): crane_version().
const build_options = @import("build_options");

// No thread-local signal stack: Zig std's default (`signal_stack_size`,
// 1 << 18) is a 256 KB thread-local array, which every thread that touches
// any thread-local pays for - V8's worker threads included, which never use
// it. The platform maps each thread's alternate stack instead
// (platform.attachSignalStack, src/platform/kit/posix/signal_stack.zig);
// build.zig's thread-local block check (tools/thread_local_size.zig) holds it.
pub const std_options: std.Options = .{ .signal_stack_size = null };

// ============================================================================
// Core Modules - Force compilation by referencing types
// ============================================================================

// Runtime infrastructure
const runtime = @import("runtime");
const webidl = @import("webidl");
const infra = @import("infra");

// The JavaScript engine, through the engine protocol (the build selects the
// adapter behind it).
const engine = @import("engine");

// WebIDL generated interfaces
const interfaces = @import("interfaces");
const namespaces = @import("namespaces");
const dictionaries = @import("dictionaries");
const typedefs = @import("typedefs");
const enums = @import("enums");
const callbacks = @import("callbacks");
const mixins = @import("mixins");

// Browser module
const browser = @import("browser");
const devtools = @import("devtools");

// Spec implementations
const dom = @import("dom");
const encoding = @import("encoding");
const url = @import("url");
const console = @import("console");
const streams = @import("streams");
const mimesniff = @import("mimesniff");
const fetch = @import("fetch");
const html_core = @import("html_core");
const html = @import("html");
const storage = @import("storage");
const trusted_types = @import("trusted_types");
const csp = @import("csp");
const hr_time = @import("hr_time");
const websocket = @import("websocket");
const permissions = @import("permissions");
const intl = @import("intl");

// Platform abstraction (VTables for native integration)
const platform = @import("platform");

// ============================================================================
// Force Zig to compile all modules by referencing their types
// ============================================================================

/// This comptime block forces Zig to analyze and compile all the interface types
/// even if they're not directly used. Without this, dead code elimination would
/// remove them from the library.
fn forceModuleCompilation() void {
    // Reference runtime types
    _ = runtime.Instance;
    _ = runtime.Context;

    // Reference the engine and its adapter
    _ = engine;

    // Reference browser types
    _ = browser.Browser;
    _ = browser.Context;

    // Reference DOM types
    _ = dom.tree;

    // Reference encoding
    _ = encoding.Encoding;
    _ = encoding.Decoder;

    // Reference URL
    _ = url.internal.url_record;

    // Reference streams (access via internal.common)
    _ = streams.internal.common;

    // Reference platform
    _ = platform.PlatformBackend;
}

// ============================================================================
// C ABI Exports - the host API (include/crane.h)
// ============================================================================

// Browsers on threads of their own and their tabs: crane_process_*,
// crane_browser_*, crane_tab_* (src/browser/capi.zig; lane cdph).
comptime {
    _ = browser.capi;
    _ = devtools.capi;
}

// ============================================================================
// C ABI Exports - Browser Lifecycle
// ============================================================================

/// Opaque browser handle for C API
pub const WhatwgBrowser = browser.Browser;

/// Create a new browser instance with default configuration.
///
/// The browser manages a single V8 isolate and supports multiple navigation
/// contexts. Storage (cookies, localStorage, IndexedDB) persists across
/// navigations.
///
/// @return Pointer to browser instance, or null on failure
pub export fn whatwg_browser_create() callconv(.c) ?*WhatwgBrowser {
    // direct-allocator: C ABI entry point has no Zig host allocator
    return createBrowser(std.heap.c_allocator);
}

/// A browser made from `allocator`, or null on failure. The browser records
/// its allocator, and `Browser.deinit` frees it with that allocator - which
/// is all `whatwg_browser_destroy` has to do.
fn createBrowser(allocator: std.mem.Allocator) ?*WhatwgBrowser {
    return browser.Browser.init(allocator, .{}) catch null;
}

/// Destroy a browser instance and free all resources.
///
/// This also destroys the V8 isolate and all associated contexts.
/// `Browser.deinit` frees the browser itself, with the allocator it was
/// made from; freeing it again here was a double free on every destroy.
///
/// @param b Pointer to browser instance to destroy
pub export fn whatwg_browser_destroy(b: ?*WhatwgBrowser) callconv(.c) void {
    if (b) |ptr| ptr.deinit();
}

/// Navigate the browser to a URL.
///
/// This creates a new V8 context while preserving storage state.
/// The previous context is destroyed.
///
/// @param b Pointer to browser instance
/// @param url URL to navigate to (null-terminated C string)
/// @return 0 on success, non-zero error code on failure
pub export fn whatwg_browser_navigate(b: ?*WhatwgBrowser, url_cstr: [*:0]const u8) callconv(.c) i32 {
    if (b) |ptr| {
        const url_slice = std.mem.span(url_cstr);
        // navigate() takes URL and context type (default to window)
        ptr.navigate(url_slice, .window) catch |err| {
            return switch (err) {
                error.OutOfMemory => -1,
                error.NotInitialized => -2,
                else => -99,
            };
        };
        return 0;
    }
    return -100;
}

/// Evaluate JavaScript code in the current browser context.
///
/// @param b Pointer to browser instance
/// @param code JavaScript code to evaluate (null-terminated C string)
/// @param result_buf Buffer to receive the result string
/// @param result_buf_len Length of result buffer
/// @return Length of result written, or negative error code
pub export fn whatwg_browser_evaluate(
    b: ?*WhatwgBrowser,
    code: [*:0]const u8,
    result_buf: [*]u8,
    result_buf_len: usize,
) callconv(.c) i32 {
    if (b) |ptr| {
        const code_slice = std.mem.span(code);
        const ctx = ptr.current_context orelse return -1;
        // The completion value, ToString'd; what the script throws fails the
        // call.
        // direct-allocator: C ABI string copy scratch buffer
        const result_alloc = std.heap.c_allocator;
        const result = ctx.evaluateScriptToString(code_slice, result_alloc) catch return -99;
        defer result_alloc.free(result);
        const copy_len = @min(result.len, result_buf_len);
        @memcpy(result_buf[0..copy_len], result[0..copy_len]);
        return @intCast(copy_len);
    }
    return -100;
}

// ============================================================================
// C ABI Exports - Runtime Initialization
// ============================================================================

/// Start the engine (call once at program start), before creating any
/// browser instance: engine.initializeEngine, which on V8 sets the RUNTIME
/// flag set before starting the platform. (`--predictable` and
/// `--hash-seed=0` belong to snapshot generation: applied to an embedding
/// application they would disable V8's parallelism, make `Math.random()`
/// deterministic and drop hash-flooding protection.)
pub export fn whatwg_runtime_init() callconv(.c) void {
    // crane.Process: the engine and every hook, once (docs/instances.md),
    // from the snapshot built into the library (browser process.zig
    // `own_snapshot`, GitHub #211) - this entry point takes no path, and none
    // is searched for: crane_process_init takes an override.
    browser.Process.ensureStarted(.{}) catch {};
}

/// End the engine (call once at program end), after destroying all browser
/// instances. An engine that cannot start again in the same process - V8 -
/// keeps its platform until the process exits.
pub export fn whatwg_runtime_shutdown() callconv(.c) void {
    engine.deinitializeEngine();
}

/// Crane's version, include/crane.h's `crane_version()`: build.zig.zon's
/// `.version`, a static NUL-terminated string. Until GitHub #492 this export
/// was `whatwg_version()`, which no header declared (it read "1.0.0", a
/// version Crane never had, until the 0.1 release), while include/whatwg.h
/// declared a `whatwg_version_string()` no library exported.
pub export fn crane_version() callconv(.c) [*:0]const u8 {
    return version_z;
}

/// `build_options.crane_version`, NUL-terminated for the C ABI.
const version_z: [:0]const u8 = std.fmt.comptimePrint("{s}", .{build_options.crane_version});

// ============================================================================
// C ABI Exports - Interface Registration
// ============================================================================

/// Get the number of registered WebIDL interfaces.
///
/// This is useful for debugging and introspection.
///
/// @return Number of registered interfaces
pub export fn whatwg_interface_count() callconv(.c) u32 {
    // Force reference to interfaces module to ensure it's compiled
    comptime {
        forceModuleCompilation();
    }
    // Return approximate count based on registered interfaces
    return 800; // Approximate number of interfaces in the full runtime
}

// ============================================================================
// Re-export Platform VTables for backward compatibility
// ============================================================================

// Re-export all platform VTable exports so existing code continues to work
// Note: Using the platform module which provides the exports

// Platform capability constants (re-export from platform module)
pub const WHATWG_CAP_CLIPBOARD = platform.exports.WHATWG_CAP_CLIPBOARD;
pub const WHATWG_CAP_TIMER = platform.exports.WHATWG_CAP_TIMER;
pub const WHATWG_CAP_NETWORK = platform.exports.WHATWG_CAP_NETWORK;
pub const WHATWG_CAP_STORAGE = platform.exports.WHATWG_CAP_STORAGE;

// Platform lifecycle exports (re-export from platform module)
pub const whatwg_platform_create = platform.exports.whatwg_platform_create;
pub const whatwg_platform_destroy = platform.exports.whatwg_platform_destroy;
pub const whatwg_platform_get_version = platform.exports.whatwg_platform_get_version;
pub const whatwg_platform_is_compatible = platform.exports.whatwg_platform_is_compatible;

// ============================================================================
// Tests
// ============================================================================

test "lib_exports - crane_version is Crane's version, build.zig.zon's" {
    try std.testing.expectEqualStrings(build_options.crane_version, std.mem.span(crane_version()));
}

// GitHub #492: crane.h declares crane_version(); tests/c_abi/crane_version.c
// includes that header and calls it from C, linked against this library's
// export (build.zig adds the C file to this suite).
test "lib_exports - crane_version, called from C through include/crane.h, is build.zig.zon's version" {
    const c = struct {
        extern fn crane_c_abi_version() callconv(.c) [*:0]const u8;
    };
    try std.testing.expectEqualStrings(build_options.crane_version, std.mem.span(c.crane_c_abi_version()));
}

test "lib_exports - module compilation" {
    forceModuleCompilation();
}

// An embedder that destroys a browser: Browser.deinit ends with its own
// `allocator.destroy(self)`, and whatwg_browser_destroy then freed the same
// pointer again with the C heap - a double free on every destroy. Under
// std.testing.allocator the second free reaches a pointer the C heap never
// handed out.
test "whatwg_browser_destroy frees a browser once" {
    const b = createBrowser(std.testing.allocator) orelse return error.BrowserCreateFailed;
    whatwg_browser_destroy(b);
}

test "whatwg_browser_create and whatwg_browser_destroy pair up on the C heap" {
    const b = whatwg_browser_create() orelse return error.BrowserCreateFailed;
    whatwg_browser_destroy(b);
}

test "whatwg_browser_destroy takes null" {
    whatwg_browser_destroy(null);
}

// GitHub #211: libcrane.a carries the engine's startup snapshot, as every
// shipped program does - a C host that passes no snapshot_path starts from
// it, as Node's embedded snapshot starts a node binary
// (src/node_snapshotable.cc SnapshotBuilder::GetEmbeddedSnapshotData). This
// suite's module is the products' graph (build.zig lib_exports_mod: the
// browser module libcrane.a is made of), so its process starts as an
// embedder's does.
test "crane_process_init with no snapshot_path starts from the snapshot built into the library" {
    const capi = browser.capi;
    try std.testing.expectEqual(capi.Status.ok, capi.crane_process_init(&.{ .struct_size = @sizeOf(capi.ProcessOptions) }));
    try std.testing.expect(browser.Process.hasSnapshot());
    // A null options pointer is the same request.
    try std.testing.expectEqual(capi.Status.ok, capi.crane_process_init(null));
    try std.testing.expect(browser.Process.hasSnapshot());
}

test "a Browser made through the C library restores its realms from the built-in snapshot" {
    const b = createBrowser(std.testing.allocator) orelse return error.BrowserCreateFailed;
    defer whatwg_browser_destroy(b);
    try std.testing.expect(browser.Process.hasSnapshot());
    try std.testing.expect(b.isUsingSnapshot());
}
