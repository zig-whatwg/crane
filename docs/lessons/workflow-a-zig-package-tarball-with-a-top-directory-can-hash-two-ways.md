# Workflow: A Zig package tarball with a top directory can hash two ways

**Date**: 2026-12-06
**Status** (2026-12-08, GitHub #209): build.zig.zon now fetches the same googlesource archive from a byte-for-byte mirror, the release asset https://github.com/zig-whatwg/boringssl/releases/download/source-5b83e5d1abf0/boringssl-5b83e5d1abf0ae0033ae52ab579d906b67633b2c.tar.gz (same content hash, N-V-__8AACkfeA4Xius8...), because a 503 from googlesource failed a cold build. Seed a cache from the URL build.zig.zon names (the mirror); googlesource's own URL still gives the same hash, and a codeload tarball still does not.
**Lesson**: Pin a large C/C++ package from an archive with no top directory (BoringSSL's googlesource `+archive`), and seed a host's Zig cache from that same URL: with the pinned Zig 0.17, `zig fetch` and the build's own fetch disagreed on GitHub's codeload tarball of BoringSSL, and the global cache keeps the raw archive under the content hash.

**Why**: GitHub's codeload tarball of a commit puts every file under `<repo>-<sha>/`, which Zig strips to compute the package's content hash. For BoringSSL at 5b83e5d1abf0 (9,155 entries, long paths), `zig fetch` stripped it (N-V-__8AACkfeA4Xius8...), but the build's fetch of the same URL, through build.zig.zon, kept the directory (N-V-__8AACkfeA4A-cu7...) and failed "hash mismatch". The global cache (`~/.cache/zig-017/p/<hash>.tar.gz`) stores the downloaded archive itself under the hash `zig fetch` computed, and a later build extracts that archive without stripping: a host seeded by `zig fetch <codeload URL>` then fails every build of a tree pinned to the stripped hash.

**What Happened**: Lane boringssl1 (queue 276) first pinned codeload, got the mismatch, then pinned boringssl.googlesource.com's `+archive` tarball - the host Chromium's DEPS fetches from, whose archive has files at its root, so nothing is stripped and both paths agree (Xius8). chat3 built. chat.local, which had been seeded with `zig fetch <codeload>` while googlesource answered 503, failed with the unstripped hash until its cached archive was replaced by googlesource's.

**Fix**:
1. build.zig.zon's `.boringssl` URL is `https://boringssl.googlesource.com/boringssl/+archive/<sha>.tar.gz`.
2. To seed a host (or retry a 503 from googlesource, which makes archives on demand): `rm -f ~/.cache/zig-017/p/<hash>.tar.gz` and `zig fetch <the same googlesource URL>`, retrying; never `zig fetch` another URL of the same commit.
3. `zig fetch` leaves its temporary directory behind (`failed to delete temporary directory ... DirNotEmpty`): delete your own `~/.cache/zig-017/tmp/.tmp-*` after it.

**Takeaway**: **A content hash is only as stable as the unpacking: pin an archive that needs no top-directory stripping, and fetch it into every cache from the pinned URL alone.**
