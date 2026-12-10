# Releasing Crane

The release tool is [`tools/release/main.zig`](../tools/release/main.zig) (`crane_release`); its file comment says what each command does. This page records what is decided about the published binaries.

## Channels

A build is for one channel, `-Dchannel=release|nightly` (default `release`; [`tools/crane_channel.zig`](../tools/crane_channel.zig)). The nightly tool passes `-Dchannel=nightly`. The channels install side by side, as Chrome and Chrome Canary do, so everything two installs could share has a name per channel:

| | release | nightly |
| :--- | :--- | :--- |
| binary (without its debug information: its `.dSYM` or `.debug` is the `-symbols` asset) | `bin/crane` | `bin/crane-nightly` |
| the C ABI library's release | `libcrane-<version>` | `libcrane-nightly-YYYY-MM-DD` |
| `--version` and the startup banner | `crane 0.1.0 (<commit>)` | `crane-nightly 2026-12-03 (<commit>)` |
| default profile directory name (macOS / XDG) | `Crane` / `crane` | `Crane Nightly` / `crane-nightly` |

The channel is fixed when the binary is built, never read from the name it was started by. The engine's startup snapshot is built into the binary and into `libcrane.a` (GitHub #211): the V8 adapter embeds the blob its generator wrote for the build's target - natively, or under Rosetta 2 or qemu-user for another architecture of the build machine's OS - and `browser` process.zig starts from it (`own_snapshot`). So a copied, moved or linked binary starts with it, and no asset ships a snapshot file; a target whose generator the build machine cannot run (another OS) carries none, and says why when it starts. The release smoke fails a program whose output says "starting without a snapshot" (`tools/release/smoke.zig`). The `snapshot` build step still writes the file, `zig-out/bin/crane_snapshot.bin`, for a host that passes one explicitly (`snapshot_path`, an override). The CLI keeps no profile on disk unless `--user-data-dir` names one; the default directory names are what a host gets from `platform.defaultDataDirectory`.

The one-line installer at the repository's root ([`install`](../install)) installs nightlies; `tests/release/install_test.zig` runs it against fixture releases, its menu on a pseudo-terminal (`script(1)`), and `tests/release/install_logo_test.zig` holds its mark to crane-www's (GitHub #215). It reads the three assets above as the release tool publishes them and puts them in one directory per nightly, `~/.crane/nightly/<tag>/`, so `current`, `previous`, `--rollback` and `--uninstall` cover every part:

| part | from | into `<tag>/` |
| :--- | :--- | :--- |
| program (`cli`) | `crane-<tag>-<target>.tar.gz` (the nightly's release, its `SHA256SUMS.txt`) | `bin/crane-nightly` (its snapshot inside); linked as `~/.local/bin/crane-nightly` |
| debug symbols (`symbols`) | `crane-<tag>-<target>-symbols.tar.gz` (the same release and sums) | `bin/crane-nightly.dSYM` or `bin/crane-nightly.debug`, beside the program, where `std.debug` looks |
| library (`lib`) | `libcrane-<tag>-<target>.tar.gz` (the `libcrane-<tag>` release, its own `SHA256SUMS.txt`) | `lib/libcrane.a` (its snapshot inside), `lib/crane-link.txt`, `include/crane.h`, and `lib/pkgconfig/crane.pc`, which the installer writes from `crane-link.txt` |

A change to these asset names or layouts is a change to the installer too. On a terminal the installer's menu chooses the parts; `--components=cli,lib,symbols` (or `--cli`, `--lib`, `--symbols`) chooses them for CI and Docker; with neither, and no terminal for the menu, it installs nothing and prints the flags.

## Release host prerequisites

- **Linux (the nightly's host, server1, and any Linux host that takes it over):** `llvm-objcopy` of LLVM 21 on PATH (Ubuntu: `llvm-21`/`llvm`), which strips the program into its `.debug` file. The tool reads `llvm-objcopy --version` and fails the target if it is missing or of another major version (`tools/release/targets.zig` `llvm_objcopy_major`), so moving to another LLVM is a change made there. GNU objcopy cannot read the aarch64 binary and the pinned toolchain's `zig objcopy` cannot strip these (12-07).
- **Network:** a cold build fetches its packages from GitHub only. BoringSSL's source, which boringssl.googlesource.com makes on demand (a 503 there failed a cold build on 2026-12-07), comes from a byte-for-byte mirror, the release asset https://github.com/zig-whatwg/boringssl/releases/tag/source-5b83e5d1abf0, with the same content hash (GitHub #209). A new BoringSSL pin gets its own mirrored asset the same way: download googlesource's `+archive/<commit>.tar.gz` into an empty directory, upload it unchanged to a `source-<short commit>` release of that fork, and check that `zig fetch <asset URL>` into an empty global cache prints the hash `zig fetch` gives for googlesource's URL before build.zig.zon names it.
- **Both release hosts:** `~/crane-release-assets/sentry-dsn` (the DSN built into the binary); on the Linux host also `sentry-auth-token` (an organization token, owner-only) and `sentry-project` (`<org>/<project>`), which the nightly's debug-file upload reads before it publishes anything.

## Dry runs keep their assets apart

`crane_release nightly --dry-run [--commit=<sha>]` builds, checks and uploads debug files exactly as the nightly does, and publishes nothing. It is dated like the nightly of its day, so it keeps its local assets under `~/crane-release-assets/builds/dryrun/` and `symbols/dryrun/`, which each dry run empties first, never in the nightly's `builds/<tag>/` or `symbols/<tag>/` (`tools/release/package.zig` `localDirs`). It holds the window queues of the hosts it builds on as the nightly does, but under its own name, `nightly-dryrun`, with the reason `dryrun/<tag>: a dry run builds here (nothing is published)` and a 4-hour lease (`tools/release/nightly_hold.zig`): it runs outside the systemd unit, so no ExecStopPost releases its holds if it dies, and a lease it outlives is not renewed - the hold lapses and the keeper raises an ALERT. The nightly's and a dry run's holds never release each other. 3a's dry run on 2026-12-07 moved its files over that night's `builds/nightly-2026-12-07` and `symbols/nightly-2026-12-07`: those local copies are the dry run's (commit 30e293db3), not the published nightly's, whose GitHub assets are intact.

## Dry runs take whichever hosts are free

The user decided this on 2026-12-09 ("go 1+2"; lane drain1). Before, a dry run held server1 and chat.local. On 12-09, snap1's dry run waited about 5 hours behind the nightly and other windows.

- **The Linux host.** `crane-pool.sh dryrun <mirror> --commit <full sha>` queues the dry run as a short window on the Linux pool host where a window queued now starts first, by its keeper's `crane-wq.sh waits`.
  - Only a host that can build the release counts: the release root, the three Sentry files and sentry-cli, the Linux V8 archives, llvm-objcopy 21 and the arm64 emulator. When none can, the command refuses and says what each host lacks.
  - The window runs `tmp/remote/release-dryrun.sh <sha>`, which builds the tool from the commit into `~/crane-release-assets/tool-dryrun` and runs it.
- **The Mac.** With `CRANE_MAC_HOSTS` set (the pool's macOS hosts, which `dryrun` passes), `nightly --dry-run` probes each Mac at its start: the release root writable, the pinned Zig, `sentry-dsn`, both macOS V8 archives, a C compiler, and its window queue's `waits`.
  - It builds the macOS targets on the ready Mac that no nightly or other dry run holds and whose running window ends first. A tie goes away from the nightly's own Mac.
  - Queued windows do not count: the dry run's hold stops any drain there, so its builds wait only for the running window.
  - When no Mac can take it, the dry run stops at once and names each Mac's reason (`tools/release/nightly_hold.zig` `chooseMac`).
  - It holds only those two hosts, under `nightly-dryrun`.
- **The nightly is unchanged.** It keeps server1, chat.local (`CRANE_MAC_HOST`), its timer and the CI runner, and it ignores `CRANE_MAC_HOSTS`.
- **A dry run prepares the release root as the nightly does.** It makes the `zig-lib` and `v8` links and the caches (`tools/release/targets.zig` `prepareRoot`). Until 2026-12-09 a dry run only named them, so the first dry run on a fresh root would have found neither.
- **The hosts that can take one**, set up on 2026-12-09:
  - Linux: server1, and server2 (root made `/opt/crane`; its Sentry files and sentry-cli were copied from server1, host to host, mode 0600).
  - macOS: chat.local, and chat3 (root made `/opt/crane`; its V8 archives and `sentry-dsn` were copied from chat.local).
  - A new host needs the same: the release root `sudo install -d -o $USER /opt/crane`, then the files above.

## No build machine's path in a published file

Every target is built under the release root (`/opt/crane`: the checkout, Zig's lib directory and the caches, `tools/release/targets.zig` `Root`), so the paths its DWARF records (comp_dir, the line table's directories) and its C sources' `__FILE__` strings name `/opt/crane/...`; Sentry shows them in every symbolicated frame, and the `-symbols` asset is public. `build-target` scans every file of each asset - the program, its symbols, the library - for the build machine's home, its user name and the pool's own directory names (`tools/release/scan.zig` `forbidden`), and refuses an asset that holds one; `crane_release scan <asset>...` runs the same scan by hand. The 2026-12-08 dry run's 12 assets held none, and its crash reports showed `/opt/crane/src/tools/crane.zig`. A build from a home directory, outside the flow, names that home in every frame.

## Which check a crash's panic call stands for: `panic-sites`

A ReleaseSafe crash in Zig's own safety checks often names no check: LLVM tail-merges a function's identical noreturn panic calls, so several checks branch to one call whose DWARF line is 0 (the 12-06 macos-arm64 crash: four branches into one `bl FullPanic.reachedUnreachable`; Zig has no `nomerge` for them, codeberg.org/ziglang/zig/issues/37915; Crane's own checks in `src/base/invariant.zig` avoid it by giving each site a callee of its own). On the release host, `crane_release panic-sites [--dry-run] <tag> <target> <offset>` takes the frame's module offset (a crash report's `instruction_addr`, or a crash log entry's `Frames:` line), unpacks that nightly's program and debug file from `~/crane-release-assets/builds/<tag>/` and `symbols/<tag>/` (a dry run's from `builds/dryrun/<tag>/` and `symbols/dryrun/<tag>/` with `--dry-run`), and prints the frame's block and every branch into it with each branch's source line and inline chain - the candidate checks. It needs LLVM's `llvm-dwarfdump`, `llvm-objdump` and `llvm-symbolizer` on PATH (LLVM 21, as for `llvm-objcopy`).

## Signing and notarizing macOS assets (planned)

The macOS nightlies are not signed with a Developer ID or notarized today, so Gatekeeper refuses a copy that a browser downloaded (README, "macOS"). This is the step `build-target` will run for the macOS targets once there is an account; none of it is implemented yet.

After the smoke run passes, and before the archive is written (the macOS program is not stripped - Apple's strip refuses a Zig-linked Mach-O, and its DWARF is in the dSYM anyway - so it reaches signing as the linker wrote it):

1. **Sign** the one Mach-O executable in the asset - `bin/crane-nightly` (`bin/crane` for a release). `lib/libcrane.a` is a static archive, which is not signed, and the `.dSYM` bundle is debug information, which is not signed either.

   ```bash
   codesign --force --options runtime --timestamp \
     --entitlements tools/release/crane.entitlements \
     --sign "Developer ID Application: <name> (<team id>)" bin/crane-nightly
   ```

   The hardened runtime (`--options runtime`) is what notarization requires. V8 generates machine code at run time, which the hardened runtime blocks unless the binary carries `com.apple.security.cs.allow-jit`, so `crane.entitlements` holds that entitlement (Chrome's helper processes carry the same one). The smoke runs again on the signed binary, so a missing entitlement fails the build instead of a user's first run.

2. **Notarize.** `notarytool` accepts a zip, a disk image or an installer package, not a `.tar.gz`, so the signed binary goes up in a zip of its own, and the target fails unless the answer is `Accepted`:

   ```bash
   ditto -c -k --keepParent bin/crane-nightly crane-nightly.zip
   xcrun notarytool submit crane-nightly.zip --keychain-profile crane-notary --wait
   ```

   A bare executable cannot have its notarization ticket stapled to it (stapling works on apps, disk images and packages), so Gatekeeper looks the ticket up online the first time the binary runs. A `.pkg` or `.dmg` for macOS, which can be stapled, is a later option.

3. **Package** the signed binary as today. `tar` keeps the signature, which is inside the binary.

**Credentials stay on the macOS build machine, never in this repository:** the Developer ID Application certificate and its private key in a keychain of their own, unlocked for the build's session (`security unlock-keychain`; `security set-key-partition-list` so `codesign` may use the key without a prompt), and the notary credentials stored once with `xcrun notarytool store-credentials crane-notary`.

**What the account holder provides:**

- an Apple Developer Program membership;
- a **Developer ID Application** certificate (created by the team's Account Holder);
- for `notarytool`, either an App Store Connect API key (the `.p8` file, its key ID and the issuer ID - preferred) or an Apple ID with an app-specific password, and the team ID.
