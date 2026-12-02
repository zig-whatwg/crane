# Release: published text names no build machine

**Date**: 2026-12-01
**Lesson**: Text a release publishes or ships is built by a pure function with a fake builder in its test, and every file copied into a tarball is read for a builder's fingerprint, not just the notes.

**Why**: A host name, domain or exact OS build in public text identifies the build machine, which the user called an attack vector (2:09 PM ET 2026-12-01).

**What Happened**: The nightly's NOTES.md, per-target summary and BUILD_INFO.txt printed the builder's node name, OS release and "ran here". A scan of the four tarballs also found the V8 PROVENANCE line (copied into `v8=`) ending in `on <hostname>`, and absolute home paths in the binaries, libcrane.a and the dSYM.

**Fix**: tools/release/notes.zig builds the texts; tests/release/notes_test.zig asserts a forbidden-string list. The V8 line keeps only "V8 <tag> (<commit>)". Embedded build paths are a separate fix (path prefix maps).
