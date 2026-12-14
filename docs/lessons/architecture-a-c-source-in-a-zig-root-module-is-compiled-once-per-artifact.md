# Architecture: A C source in a Zig root module is compiled once per artifact - share it as a library

**Date**: 2026-12-14
**Lesson**: When many artifacts of one configuration add the same C or C++ source to their own root modules, Zig compiles it once per artifact, even from byte-identical command lines. Compile it once into a static library, and link that library into each artifact.

**Why**: Zig caches a C object under its compilation, so each Compile step pays for its own copy. A static library is a Compile step of its own. Libraries of identical configuration hash the same, so the first one builds and every later one is a cache hit. That is how the thread-sanitized path already shared the V8 wrapper.

**What Happened**: GH #445: a cold `zig build test` on server2 left 26 `v8_wrapper.o` files of 22,969,392 bytes each, in 26 cache entries, one per test executable that links the engine. `--verbose-cc` printed the same clang line for each, apart from its temporary output path. That is 0.57 GB written and 25 needless compiles of the largest C++ file, on every cold build: a new mirror, a cache reset, a CPU-flag change. A warm build after a src/ change compiled none, so the waste never showed in a warm gate's numbers.

**Fix**:
1. The engine build protocol's `LinkRequest` has `one_of_many`: the artifact is one of many that link the engine in one configuration. build.zig sets it on the tests' link only. The products keep their own link.
2. Under `one_of_many`, the V8 adapter's `addSource` compiles the wrapper as a static library, as the root module would compile it: the same target and mode, and the module's C sanitizer (in Debug, `-fsanitize=undefined`). It sets `bundle_ubsan_rt = false`, because the executable links that runtime once.
3. The executables reference the wrapper's symbols, so the linker still takes the one object whole.
4. On the tests/dom set, the build now leaves one `v8_wrapper.o` and one `libv8_wrapper.a`. The tests pass as before.

**Takeaway**: **Count a C source's objects in the cache: one per artifact means a per-artifact compile. Give many artifacts one library of identical configuration instead.**
