//! libcrane: Crane's C library (include/crane.h)
//!
//! The root of libcrane.a (the crane-lib and crane-lib-release build steps):
//! it exports the host API include/crane.h declares - crane_version(), and
//! the process, Browser, tab and MCP calls src/browser/capi.zig and
//! src/devtools/capi.zig export - and compiles every module a Browser needs.
//!
//! ```c
//! #include "crane.h"
//!
//! crane_process_init(NULL);
//! crane_browser_t *browser = NULL;
//! crane_browser_create(NULL, &browser);
//! crane_tab_id tab = 0;
//! crane_tab_create(browser, "https://example.com", false, &tab);
//! crane_evaluate_result_t result;
//! crane_tab_evaluate(browser, tab, "document.title", 14, 0, &result);
//! crane_evaluate_result_free(&result);
//! crane_browser_destroy(browser);
//! ```
//!
//! Until GitHub #519 it also exported a header-less whatwg_* API -
//! whatwg_runtime_init/shutdown, whatwg_browser_create/destroy/navigate/
//! evaluate, whatwg_interface_count - which crane.h's calls replace, and
//! re-exported the platform backend's whatwg_platform_* calls, which are
//! libcrane_platform's own (crane_platform_*, include/crane_platform.h).
//! examples/c-consumer/main.c is the C program the nightly links against it.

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
}

// ============================================================================
// C ABI Exports - the host API (include/crane.h)
// ============================================================================

// Browsers on threads of their own and their tabs: crane_process_*,
// crane_browser_*, crane_tab_* (src/browser/capi.zig; lane cdph).
comptime {
    _ = browser.capi;
    _ = devtools.capi;
    // What whatwg_interface_count's body referenced, until GitHub #519
    // retired it: the same modules analyzed, as before.
    forceModuleCompilation();
}

// ============================================================================
// C ABI Exports - the library's version
// ============================================================================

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

test "a Browser made in the C library's module graph restores its realms from the built-in snapshot" {
    const b = try browser.Browser.init(std.testing.allocator, .{});
    defer b.deinit();
    try std.testing.expect(browser.Process.hasSnapshot());
    try std.testing.expect(b.isUsingSnapshot());
}
