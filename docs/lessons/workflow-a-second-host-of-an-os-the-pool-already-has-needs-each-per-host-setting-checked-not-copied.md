# Workflow: A second host of an OS the pool already has needs a check of each per-host setting, not a copy

**Date**: 2026-12-08
**Lesson**: When a pool host joins beside one of the same OS, copy the first host's layout. Then check each per-host setting against the new host: some only clamp what the host can use, and some depend on the hosts reaching each other, which no host of that OS has done before.

**Why**: Until server2 joined, server1 was the only Linux host. Its settings were sized for its own 61 GB, and no Linux host had ever opened a connection to another. pool_follow moves a mirror by running ssh from the old home to the new host, and every Mac already resolved bare names through its search domain (localdomain).

**What Happened**: Lane srv2 joined server2 (same CPU as server1, 122.7 GiB) on 2026-12-08:
- **Names.** server1 and server2 could not reach each other: `ssh server2` failed on server1 with "Temporary failure in name resolution", and the reverse failed too. The router's DNS knows them only as `server1.localdomain` and `server2.localdomain`. The Macs search localdomain, but systemd-resolved on Ubuntu had no search domain (`search .`). Every Mac to Linux hop worked, so nothing had shown it.
- **Keys.** Each host hops with its own key: chat.local uses the Mac's ed25519, chat2 the gmail RSA, and chat3 and server1 their own "crane pool" keys. server2 needed all four in its authorized_keys, plus a key of its own appended on the four other hosts.
- **The -j clamp.** server1's ~/crane-zig.conf caps the zig shim's root compiles at ROOT_MAX=17, which is its 61 GB less 8 GB headroom at 3 GB a root. Copied unchanged, it gives server2 the same 17 roots with 121 GB free: the shim computes (121 - 8) / 3 = 37 and clamps it to 17.
- **Release archives.** A Linux gate can pass -Dv8-dir=~/crane-release-assets/v8/... for linux-arm64. Only server1 had that directory, because the nightly made it there.
- **Packages.** An older tree (main before BoringSSL) failed to configure on server2: its curl_build.zig panicked ("curl links 0 artifact(s) ... named 'mbedtls'") in the first configure pass, before Zig had fetched the lazy mbedtls package. On server1 the package was already on disk. `zig build --fetch=all` could not fill the gap either: every zig-whatwg/curl version declares a lazy git dependency on github.com/hexops/brotli, which no longer exists (404 from every host, server1 included).

**Fix**:
1. `~/.ssh/config` on both Linux hosts: `Host server1` / `HostName server1.localdomain`, and the same for server2. It is user-level, needs no root, and covers ssh and rsync over ssh, which is all pool_follow uses.
2. server2's authorized_keys = server1's plus server1's pool key. server2's own key "bcardarella@server2 (crane pool)" is appended on server1, chat.local, chat2.local and chat3.local. Then each hop is tested both ways (POOL_HOP_SSH, accept-new).
3. ROOT_MAX=32 (one root per hardware thread: 32 x 3 GB + 8 GB = 104 of 122 GB) and crane-max-jobs 6 on both servers once server1 also had 122.7 GiB. HEAVY_GB=13 stays, so eight ReleaseSafe runner compiles now fit at once instead of four.
4. ~/crane-release-assets/v8 is copied (data only: no tokens, no builds), and podman, qemu-user and libc6-arm64-cross are installed (u06), so a gate's linux-arm64 steps run on either host.
5. Package archives are seeded into the new host's global cache: every `~/.cache/zig-017/p/<hash>.tar.gz` the old host has and the new one lacks (87 archives, 1.16 GB). They are immutable by hash, so a union copy is safe. Zig 0.17 looks first in the project's `zig-pkg/<hash>/`, then unpacks `$ZIG_GLOBAL_CACHE_DIR/p/<hash>.tar.gz` with no network, and only then fetches the URL. This was checked with a build.zig.zon whose url could not resolve: it built with the archive present and failed without it.
6. Proof: a cold wpt-runner build and `zig build test`, with the same totals as server1's gate on the same tree. Then server1's own frozen generation runner, run on server2 over the whole worklist (15,126 files) against server1's full run of it. 1,908,500 against 1,908,501 subtests passed; the one difference is a file already listed as timing-bound.

**Takeaway**: **Copying the first host's layout is the start, not the end: re-derive anything sized for that host, test every host-to-host hop in both directions, and seed the package cache, since a package whose source is gone exists only where it was fetched before. A second host of an OS is the first time hosts of that OS reach each other.**
