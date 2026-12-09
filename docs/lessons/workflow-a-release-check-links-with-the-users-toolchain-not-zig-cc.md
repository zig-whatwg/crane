# Workflow: A release check links with the user's toolchain, not zig cc

**Date**: 2026-12-08
**Lesson**: A check that proves "a user can link this" must link the way the user does, with the system's own `cc`. `zig cc` adds what the user's compiler will not.

**Why**: A Zig link brings libc, libm and its compiler runtime by itself. The release library's link line (lib/crane-link.txt) is generated from the build graph's declared system libraries, and the graph never declares libm because Zig never needed to be told. A check that links with `zig cc` therefore passes on a line that is missing libraries. gcc and GNU ld link only what the line names.

**What Happened**: GitHub #225: the published linux-x86_64 libcrane's crane-link.txt was `-lgcc_s`. A user's `cc main.c ... libcrane.a $(cat crane-link.txt)` failed on about 90 libm symbols (nearbyint, pow, atan2...). The nightly's own library consumer check had passed every night, because on Linux it linked with `zig cc`. On macOS it already used Apple's `cc`, where libm is part of libSystem, so nothing was missing there.

**Fix**:
1. tools/release/bundle_archive.zig takes the library's target, and for a glibc target appends glibc's split libraries (`-lm -lpthread -ldl -lrt`): separate libraries before glibc 2.34 (the floor is 2.31), empty stubs after. build.zig passes the target as tags read from the artifact, so it names no OS.
2. tools/release/main.zig `libraryConsumerCheck` links a native Linux target with the host's `cc`. A target the host has no C toolchain for (linux-arm64 on the release host) still links with `zig cc`, and the log says so.

**Takeaway**: **When a check stands in for a user, it uses the user's tools: a Zig toolchain fills gaps the user's compiler leaves open.**
