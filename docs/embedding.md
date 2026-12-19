# Embedding Crane

Crane embeds two ways: as a Zig package (`crane-lib`), or as a C library from the `libcrane-<tag>` release.

## From Zig (`crane-lib`)

Crane is a Zig package. V8 is not in it - point `-Dv8-dir` at an unpacked V8 archive (see [Getting V8](building.md#getting-v8)):

```bash
zig fetch --save git+https://github.com/crane-casa/crane#v0.1.0     # or #main for the newest
```

```zig
// build.zig
const crane = b.dependency("crane", .{
    .target = target,
    .optimize = optimize,
    .@"v8-dir" = b.option([]const u8, "v8-dir", "An unpacked V8 15.7.112.43 archive") orelse "",
});
exe.root_module.addImport("crane", crane.module("crane"));          // the Zig API
// or the C ABI: exe.root_module.addImport("crane_c", crane.module("crane-c"));
//               exe.root_module.linkLibrary(crane.artifact("crane"));
```

```zig
const crane = @import("crane");

var rt = try crane.initRuntime(.{}); // the snapshot built into Crane; .snapshot_path overrides it
defer rt.deinit();
var browser = try crane.Browser.create(allocator, .{});
defer browser.deinit();
try browser.navigate("data:text/html,<title>Hello</title>");
var result = try browser.eval("\"ran \" + (6 * 7)");
defer result.deinit();
```

[`examples/zig-consumer/`](../examples/zig-consumer/) is a complete consumer of both the Zig API and the C ABI (`zig build test -Dv8-dir=<dir>` builds and runs them; each prints `ran 42`). Every nightly builds a copy of it against Crane fetched by URL and hash - what `zig fetch` gives a dependent project, which holds only `build.zig.zon`'s `.paths` - and runs it (`crane_release package-check`).

The C ABI ([`include/crane.h`](../include/crane.h)) is thread-safe: every call blocks until the Browser's thread answers, and each options struct begins with `struct_size`.

### The back/forward cache

A Browser keeps up to 8 pages its tabs left, for 600 s, so that going back shows one again without loading it (Firefox's cap, Blink's time to live). Under memory pressure it gives them back: all of them at the OS's critical level, all but the newest 3 at its warning, and it keeps no more than that until the level drops - the level the platform reads (macOS's memory-pressure source; on Linux, `/proc/meminfo` and the process's cgroup) or a CDP client simulates (`Memory.simulatePressureNotification`). An embedder that never goes back - a crawler, a page dump - can turn the cache off, or size it:

```zig
var browser = try crane.Browser.create(allocator, .{
    .back_forward_cache_size = 0, // none kept (Chrome's --disable-back-forward-cache); default 8
    .back_forward_cache_ttl_seconds = 60, // default 600
});
```

From C, `crane_browser_options_t` has `disable_back_forward_cache`, `back_forward_cache_size` and `back_forward_cache_ttl_seconds` (0: the defaults), as Android WebView's `setBackForwardCacheEnabled` and `BackForwardCacheSettings`.

A Browser exposes the [TestUtils Standard](https://testutils.spec.whatwg.org/)'s `TestUtils` namespace (`TestUtils.gc()`) only when it is created with `.enable_test_utils = true` (C: `enable_test_utils` in `crane_browser_options_t`; crane: `--enable-test-utils`). It is off by default, as the Standard asks of a shipping configuration; an embedder that runs tests which use it, such as web-platform-tests, turns it on. Every window and worker of the Browser follows the setting.

## Embedding Crane from C

The `libcrane-<tag>` release has `libcrane-<tag>-<target>.tar.gz` for each target. `lib/libcrane.a` is one self-contained static library - Crane, its JavaScript engine, the engine's C++ runtime and the C libraries Crane compiles in - so a C program links nothing else of Crane's; it keeps its debug information, so it is large. `lib/crane-link.txt` holds the system libraries and frameworks to link beside it (on Linux, glibc's `-lm -lpthread -ldl -lrt` too: a system `cc` links only what it is told), and `include/crane.h` the API. The engine's startup snapshot is inside `libcrane.a`: `crane_process_init` with no `snapshot_path` starts from it (a path overrides it, [`include/crane.h`](../include/crane.h)):

```bash
tag=libcrane-v0.1.0 target=linux-x86_64
tar -xzf $tag-$target.tar.gz
cc app.c -I$tag-$target/include $tag-$target/lib/libcrane.a $(cat $tag-$target/lib/crane-link.txt) -o app
```

The installer can install the library too (`--lib`), with a `pkg-config` file: `cc app.c $(pkg-config --cflags --libs crane)` ([the installer](install.md#the-installer)).

[`examples/c-consumer/main.c`](../examples/c-consumer/main.c) loads a page and prints `ran 42`; the release pipeline links and runs it against every library asset before it publishes one, with the system's own `cc` (`linux-arm64`, which the release host has no C toolchain for, with `zig cc`).
