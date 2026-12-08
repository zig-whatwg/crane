# Architecture: A Zig static library records its link inputs but does not absorb them

**Date**: 2026-12-07
**Lesson**: `b.addLibrary(.{ .linkage = .static })` with `linkLibrary`/`addObjectFile` on its module writes an archive of the library's OWN objects. The libraries it links are remembered for whatever later links it inside the same build graph (an executable, a dependent Zig package) - they are not copied into the archive. A `.a` shipped on its own to a C user is therefore missing everything it depends on.

**Why**: Inside a build graph, Zig resolves a static library's link inputs when an executable links it, so the thin archive works there - the Zig-module and C-ABI consumers in examples/zig-consumer, which name crane as a dependency, always linked. Nothing in the build tested the archive the way a C user gets it: alone.

**What Happened**: GitHub #116 (found writing the website's embedding page): the nightly's `lib/libcrane.a` (234 MB on macOS) had 339 undefined `v8::` symbols and `_curl_easy_init` undefined; a C program could not link it. Lane infra1's red (12-07) reproduced it on Linux: `zig cc main.c libcrane.a -lm -lpthread -ldl` failed with `ld.lld: undefined symbol: nghttp2_*`.

**Fix**: Lane infra1, queue 268 / #116: build.zig's `libraryBundle` walks the release library's module graph (each module's static-library artifacts, recursively, and archive files; the system libraries and frameworks named) and tools/release/bundle_archive.zig merges every archive into one with the pinned `zig ar` (`qcL`, then `s`), in the inputs' own format, writing `lib/crane-link.txt` for the system part. The library bundles compiler-rt (and the UBSan runtime where the C code is fully checked). The nightly links examples/c-consumer against the unpacked library asset alone and runs it on every target before publishing.

**Takeaway**: **Test a shipped library the way its users get it: unpacked alone, linked by a plain C program, and run.**
