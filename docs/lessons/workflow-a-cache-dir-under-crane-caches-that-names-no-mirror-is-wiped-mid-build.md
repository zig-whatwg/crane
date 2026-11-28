# Workflow: a cache dir under ~/crane-caches that names no mirror is wiped mid-build

**Date**: 2026-11-28
**Lesson**: On a pool host, an explicit `--cache-dir ~/crane-caches/<anything but a mirror's name>` is not protected by the build slot your job holds. When free disk drops below the line, any finished job arms `~/crane-cache-wipe.sh`, whose first pass moves aside every `~/crane-caches/<name>` with no `~/crane-work/<name>` ("mirror gone"), running build or not. The build then fails on missing cache files ("failed to open .../o/<hash>/crane_zcu.o: FileNotFound", "ld.lld: cannot open .../libexpat.a", a generated header such as `jconfig.h` "file not found"). Put a job's extra caches INSIDE the mirror's own cache, `$ZIG_LOCAL_CACHE_DIR/<sub>` (crane-remote.sh exports it): the wipe never touches the cache of a mirror whose job holds a slot.

**Why**: crane-cache-wipe.sh's `busy` check matches a slot holder's MIRROR name against the cache directory's name, so `rel2-c-release` is never "busy" even while the rel2-c job building in it runs. The wipe is selective by design (moving a busy mirror's cache would pull it from under a build). A sibling directory with another name falls outside that design.

**What Happened**: Lane rel2's gate scripts set `CRANE_RELEASE_CACHES=~/crane-caches/rel2-c-release` (chat.local) and `~/crane-caches/rel2-l-release` (server1), so each release target got its own cache. On 2026-11-28 both hosts' wipes logged "wiped cache rel2-c-release (mirror gone)" (3:08 AM ET, free 296 GB) and "rel2-l-release (mirror gone)" (5:31 AM ET, free 326 GB). The macos-arm64 and linux-arm64 builds running in those caches failed within seconds of the wipe, after earlier runs from the same caches had passed. `~/crane-cache-wipe.log` names each wipe.

**Fix**: `CRANE_RELEASE_CACHES="$ZIG_LOCAL_CACHE_DIR/release"` and the cold-rebuild step's cache at `"$ZIG_LOCAL_CACHE_DIR/cold"`. The production nightly is unaffected: its caches live in `~/crane-release-assets/caches`, outside `~/crane-caches`.

**Takeaway**: **On a pool host, every cache a job builds in lives under that job's own mirror cache (`$ZIG_LOCAL_CACHE_DIR/...`); a `~/crane-caches/<other-name>` dir is "mirror gone" to the wipe and can vanish mid-build. A build that fails on missing `o/<hash>` files: read `~/crane-cache-wipe.log` first.**
