# Workflow: `zig fetch` stores a tarball with its top directory, and the build then hashes it differently

**Date**: 2026-11-27
**Lesson**: Zig 0.17's `zig fetch <url>` prints the hash of a tarball's contents with its single top-level directory stripped, but keeps the UNSTRIPPED tree in the global cache's `p/<hash>.tar.gz`; a build that later finds that cache entry unpacks the extra directory, hashes that, and fails with "hash mismatch" against the very hash `zig fetch` printed.

**Why**: The command-line fetch and the build's own fetch disagree on what they store. A package the build fetches itself (from the URL) is stored stripped, so every package fetched only by builds is consistent (nghttp2's `p/` entry starts at its files; SQLite's, stored by `zig fetch`, starts at `sqlite-autoconf-3540100/`). The printed hash is the right one: on a machine whose cache never saw `zig fetch`, the build computes it.

**What Happened**: Lane rel2 pinned sqlite.org's `sqlite-autoconf-3540100.tar.gz` in build.zig.zon with the hash `zig fetch` printed on server1 (its SHA3-256 matched sqlite.org's page). On chat.local the build accepted that hash and unpacked the amalgamation at the package root; on server1 - where the `zig fetch` had been run - the same build failed: `hash mismatch: manifest declares N-V-__8AAIAUxgDw... but the fetched package has N-V-__8AAIAUxgAKpot...`, and the package directory held `sqlite-autoconf-3540100/sqlite3.c`. Listing `~/.cache/zig-017/p/<hash>.tar.gz` showed the unstripped tree. Taking the second hash would have made the pin pass only on machines that ran `zig fetch`, and fail everywhere else.

**Fix**:
1. Keep the hash a cache-less fetch computes: `zig fetch` with a throwaway `ZIG_GLOBAL_CACHE_DIR` prints it (both hosts agreed), and a build on a clean cache accepts it.
2. Delete the `p/<hash>.tar.gz` a `zig fetch` left in a shared global cache (and the mirror's `zig-pkg/<hash>/`), so the next build fetches and stores it itself.
3. A tool that must know a package's hash before a build (tools/release/main.zig `package-check`, which names crane by `file://` URL and hash) runs `zig fetch` with a throwaway global cache and lets the consumer's build fetch the URL.
4. Build paths inside such a package from the stripped root (`upstream.path("sqlite3.c")`).

**Takeaway**: **Never let `zig fetch` write a shared global cache: it stores a single-top-directory tarball unstripped under the stripped tree's hash, and the next build there fails a hash that is right. Take a pin's hash from a throwaway cache, and when two machines disagree on a hash, look in `p/` before changing the pin.**
