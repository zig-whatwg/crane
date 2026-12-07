# Architecture: Chromium's libc++ linked without the engine brings the engine's link needs

**Date**: 2026-12-06
**Lesson**: An artifact that links Chromium's libc++ (libc++_chromium.a) through anything but V8's own link also needs the two things V8's link had been giving it on Linux: the archive's system libraries (libgcc_s's unwinder) and, under -Dsanitize-thread, weak `__cxa_guard_*` definitions that keep the archive's cxa_guard.o out beside Zig's static TSan runtime.

**Why**: Chromium's libc++abi calls `_Unwind_*` from libgcc_s on Linux. V8's system-libs.txt names it (`-ldl -lpthread -lrt -lgcc_s`), so every artifact that linked the engine got it without anyone saying so. Under ThreadSanitizer, Zig links its runtime statically on Linux, and the runtime's interceptors DEFINE `__cxa_guard_acquire/release/abort`. A C++ reference to a function-local static loads cxa_guard.o from libc++_chromium.a, and the link then fails with three duplicate symbols. v8_wrapper.cpp's weak guards (CRANE_V8_WRAPPER_APART_FOR_TSAN) had prevented that, but only in artifacts that link the engine. macOS hides both problems: libSystem holds the unwinder, and the TSan runtime there is a dylib.

**What Happened**: Lane boringssl1 (queue 276) compiled BoringSSL against the engine's C++ library (the engine build protocol's `cxxLibrary`) and linked its runtime into the kit's network module. The macOS gate was green. The Linux gate then failed in two places:
- `zig build test`: 70 failed steps, with 1,136 undefined `_Unwind_*` references in network test executables that link without V8;
- TSan verify: the fetch test executable failed with duplicate `__cxa_guard_*`.

**Fix**:
1. `cxxLibrary` in src/runtime/engines/v8/engine_build.zig returns `Resolved.system_libs` as `system_libraries`, and the kit's `linkRuntime` links them.
2. src/platform/kit/curl/boringssl/tsan_guards.c holds weak `__cxa_guard_*` that trap. It compiles to nothing unless the target is `__linux__` and `__has_feature(thread_sanitizer)` holds (Zig compiles an instrumented module's C files with -fsanitize=thread). `linkRuntime` adds it, so the kit needs no build flag. The runtime's strong definitions win the final link.

**Takeaway**: **When a library starts linking the engine's C++ runtime on its own, give it everything the engine's link gave that runtime: its system libraries and its sanitizer arrangements. Run the Linux gate before trusting a green macOS one, because macOS supplies both silently.**
