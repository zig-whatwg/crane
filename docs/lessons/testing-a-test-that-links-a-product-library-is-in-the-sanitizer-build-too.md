# Testing: A test that links a product library is in the sanitizer build too

**Date**: 2026-12-16
**Lesson**: A test executable that links a product's static library (libcrane, as an embedder links it) is compiled in every `-Dsanitize-thread` configuration, and the product library cannot compile there: build the library the test links from the same root and modules with the tests' engine link when the sanitizer is on, and build any plain program that links it with the sanitizer too.

**Why**: Zig keeps the sanitizer flag on the module. The product library's root module carries the product's engine link - the engine adapter's C++ compiled inside it - and its imported modules are the ones the test executables share, which `instrumentForThreadSanitizer` marks. Compiled in that configuration, the adapter's C++ meets Zig's own libc++ macros beside the engine's (the same failure testing-a-test-made-on-a-products-module-carries-the-products-link.md describes for a test rooted on a product's module). The tests' engine link compiles that C++ apart in a sanitizer build; the product's does not. And a library whose Zig code is instrumented references the sanitizer's runtime (`__tsan_func_entry` and the rest), which Zig links only into a program built with the sanitizer.

**What Happened**: The C API suite (tests/c_abi, GitHub #521) links the Debug libcrane bundled into one archive (libraryBundle), as the release ships it. `zig build test-c-abi -Dsanitize-thread` failed on Linux: "'_LIBCPP_HARDENING_MODE' macro redefined" and 23 more errors in `zig build-lib` of libcrane. With the tests' engine link the library compiled, and the suite's helper program (c_api_unstarted.c, not a test executable, so not instrumented) failed to link with 41 undefined `__tsan_*` symbols - which is also the proof that the archive's Crane code is instrumented.

**Fix**:
1. build.zig: `const c_api_lib = if (!sanitize_thread_option) crane_lib else <a static library rooted at src/lib_exports.zig with crane_mod's imports, the platform link and tests_engine_link>`; bundle that.
2. The helper program: `if (sanitize_thread_option) exe.root_module.sanitize_thread = true;`.

**Takeaway**: **A product library in a test is still in the sanitizer build: under -Dsanitize-thread link the tests'-engine-link build of the same library, and sanitize every program that links it.**
