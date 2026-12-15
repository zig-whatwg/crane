# Workflow: A Zig 0.17 package mirror is the cache's files copied, never `zig fetch`ed back

**Date**: 2026-12-15
**Lesson**: Zig 0.17's global cache keeps each package as the file `p/<hash>.tar.gz`; a mirror is those files copied out unchanged, and a rebuild from it copies them back into `$ZIG_GLOBAL_CACHE_DIR/p/` unchanged. `zig fetch <local tarball>` prints the right hash but stores the package one directory too deep, so the build rejects it.

**Why**: Older Zig kept extracted package directories under `p/<hash>/`, and the release runbook was written for that layout: it tarred `p/*/` and restored with `zig fetch <asset>`. Under 0.17 the extracted trees live in the project's `zig-pkg/`, and `p/` holds the compressed packages themselves. A `zig fetch` of such a file wraps it again (`<hash>/<hash>/...`), which still prints the expected hash, so the hash check passes while the restored cache is unusable.

**What Happened**: The 0.1.0 dependency mirror (lane rel03): the runbook's `p/*/` glob matched nothing and produced one bogus tarball and a MISMATCH. Copying `p/*.tar.gz` gave 27 tarballs, each giving back its own hash. The first offline proof restored them with `zig fetch` and `zig build` rejected all 10 top-level packages with "hash mismatch"; the second copied them into `p/` unchanged, cut the network with `https_proxy`/`http_proxy` set to a dead port (Zig 0.17 honours them: a control fetch failed with ConnectionRefused), and every package resolved and the build configured. The one package missing, curl's lazy `brotli` from a deleted repository, is one Crane never uses (GitHub #496).

**Fix**: docs/releasing.md step 2 copies `"$ZIG_GLOBAL_CACHE_DIR"/p/*.tar.gz` and "Rebuilding from tags alone" copies the assets back; the deps-v0.1.0 release notes say the same.

**Takeaway**: **Check a mirror by restoring it into an empty cache with the network cut and running the build, not by its hashes: a hash check passes on a package the build cannot use.**
