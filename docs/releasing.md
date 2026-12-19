# Releasing Crane

How to cut a Crane release - the first, 0.1.0, and every one after it - and what is decided about the published binaries. A release is the nightly's pipeline on the release channel (the user, 2026-12-15 3:29 AM ET): the same tool, [`tools/release/main.zig`](../tools/release/main.zig) (`crane_release`, its file comment says what each command does), the same targets, checks, symbols and notes, published as a GitHub release and installed by the [installer](../install). Main runs the release; a lane prepares it.

Times are US Eastern. `<sha>` is the release commit's full 40-digit SHA, `X.Y.Z` the version (`0.1.0`), `X.Y` its minor line (`0.1`).

## The release, step by step

1. [Preconditions](#preconditions): the milestone closed, main's gates green, code freeze, then a WPT generation and a performance round measured at the release commit and published.
2. [The version](#versions): build.zig.zon says `X.Y.Z` (one edit; `lint-version-literals` proves nothing else needs one).
3. [Dependencies](#dependencies-and-their-tags): tag the forks `crane-X.Y.Z`, mirror the third-party archives as `deps-vX.Y.Z`, check the frozen V8 and toolchain releases.
4. [Branch and tag](#branches-and-tags): the `X.Y` branch and the annotated tag `vX.Y.Z`, pushed.
5. [Build and publish](#building-and-publishing): `crane_release release vX.Y.Z --commit=<sha>`, a dry run first.
6. [Verify](#verifying-a-release): install from the published assets on a clean macOS account and in a clean Linux container, run the release smoke, check the macOS signature from a second Mac.
7. [README, CHANGELOG and crane-www](#readme-changelog-and-crane-www): fill the placeholders, publish the site.
8. [After the release](#after-the-release): main's version to the next `-dev`, the milestones, the branch protection.

[Patch releases](#patch-releases) and [rolling back](#rolling-back) follow.

## Preconditions

- **The milestone is closed:** `gh issue list --repo crane-casa/crane --milestone X.Y --state open` prints nothing.
- **Main is green at `<sha>`:** its merge's gates (`merge_gate` for the last merge), the full worklist sweep of that commit, and the release smoke (`zig build crane-release -j2 -Dcpu=apple_m1`, then `crane --dump-dom 'data:text/html,<body><script>document.body.textContent=6*7</script>'` prints exactly `<html><head></head><body>42</body></html>`; AGENTS.md "The release crane runs before every merge").
- **Code freeze, then the release numbers, measured at the release commit:** once the last change for the release has merged, main's head is the release commit `<sha>`, and nothing else merges until it is tagged. **Release numbers are always measured at the release commit** (the user, 2026-12-15 5:10 AM ET): a fresh WPT generation of `<sha>` (`zig build wpt-progress -j2`, `gh-pages` pushed) and a fresh performance round of `<sha>` (the performance site), after the freeze and before tagging - never an earlier generation's or round's. For 0.1.0 also the Lightpanda per-area comparison at that generation (the user's 0.1 goal, 2026-10-20). Their numbers fill the `{{GEN_*}}`, `{{LP_*}}` and `{{PERF_*}}` placeholders of README.md, CHANGELOG.md and crane-www in one final docs commit, which is the commit tagged. WPT subtests are the WPT files' alone: Crane's own tests (`tests/wpt/crane/`) are reported apart and never added to them.
- **The nightly of `<sha>` built:** a nightly or `crane_release nightly --dry-run --commit=<sha>` passed every target and the package check.

## Versions

**Semantic versioning is for now only** (the user, 2026-12-16 10:12 AM ET: "when we get closer to 1.0 or for 1.0 we're going to abandon the semantic versioning of Crane. Being a browser that should remain backwards compatible 'forever' means that we cannot really follow semver. For now semver is fine"). A browser keeps old pages working indefinitely, so a "breaking change" major version does not fit it. The scheme that replaces semver is decided near or at 1.0; until then, versions stay `X.Y.Z`.

`build.zig.zon`'s `.version` is Crane's version, written nowhere else (the user, 2026-12-15 3:37 AM ET: "there should be one version string in build.zig.zon and it should be used everywhere that needs a version number"). build.zig reads it (`package_version`) and hands it on; `zig build lint-version-literals` (part of `zig build test`; [`tools/lint_version_literals.zig`](../tools/lint_version_literals.zig)) fails when the version - `X.Y.Z`, or the user agent's `Crane/X.Y` - is written as a literal anywhere in build.zig, the installer, `src/`, `tools/`, `tests/` or `include/`, except a line [`tools/version_literals_allowlist.txt`](../tools/version_literals_allowlist.txt) lists as another program's version. **A version bump is one edit, to build.zig.zon; the lint proves nothing else needs changing.**

| What states it | Where | A release reads | A nightly reads |
| :--- | :--- | :--- | :--- |
| `--version`, the startup banner, crash log and crash report | `-Dcrane-version` (default: the zon's), [`tools/crane_channel.zig`](../tools/crane_channel.zig) | `crane 0.1.0 (<sha9>)` | `crane-nightly 2026-12-15 (<sha9>)` |
| CDP `Browser.getVersion` product, `/json/version` Browser | [`src/devtools/server.zig`](../src/devtools/server.zig) | `Crane/0.1.0`, revision `@<sha>` | the same (the zon's version) |
| The user agent's product token; UA-CH brand and full version | [`src/fetch/internal/user_agent.zig`](../src/fetch/internal/user_agent.zig) | `Crane/0.1`; `0`, `0.1.0` | the same |
| MCP `serverInfo.version`; WebDriver `browserVersion` | `src/devtools/mcp/server.zig`, `src/webdriver/protocol.zig` | `0.1.0` | the same |
| libcrane `crane_version()` (`include/crane.h`) | [`src/lib_exports.zig`](../src/lib_exports.zig) | `0.1.0` | the same |
| WPT reports' `browser_version` | `tests/wpt_runner/wpt_test_ids.zig` | `0.1.0+<sha9>` | (runs on main: the zon's) |
| `crane.pc` `Version:` | the installer | `0.1.0` | `2026.12.15` |

The channel is chosen when the binary is built (`-Dchannel=release|nightly`, [Channels](#channels)): a nightly keeps its identity - its binary name `crane-nightly`, its date as its `--version`, its profile directory - and states the zon's version everywhere else. The release tool stamps a release with its tag's version and refuses a tag whose version is not the zon's (`targets.releaseVersion`), so a release can only publish the tree that says it is that version.

Between releases main's version is the next one's pre-release: right after tagging `v0.1.0`, main's build.zig.zon goes to `0.2.0-dev` ([ruling rel01-2] R3), and nightlies then state `Crane/0.2`. The `0.1` branch stays `0.1.N`.

## Dependencies and their tags

A patch release must rebuild from tags alone, years later, after any third-party URL is gone. Every input a release build fetches or embeds, and how it is held:

| Dependency | Pinned as | Held for a patch release by |
| :--- | :--- | :--- |
| curl (Crane's fork) | build.zig.zon `git+https://github.com/crane-casa/curl#<commit>`, content hash (`56d4348939b9` since GitHub #203 backported upstream curl's busy-loop fix for paused transfers; `e3e1c4a9cfc9` from GitHub #230, which dropped the package's dead brotli dependency) | tag `crane-X.Y.Z` on crane-casa/curl (a branch can be force-pushed; a tag keeps the commit reachable) |
| nghttp2 (Crane's fork) | `git+https://github.com/crane-casa/nghttp2#<commit>` (`c62429a6f83c`) | tag `crane-X.Y.Z` on crane-casa/nghttp2 |
| BoringSSL | release asset of crane-casa/boringssl `source-5b83e5d1abf0`, content hash | that release (Crane's own mirror of googlesource's archive, GitHub #209); never re-uploaded |
| Brotli, libjpeg-turbo, NanoSVG, Expat, Mbed TLS | `codeload.github.com` archives of upstream commits, content hashes | the `deps-vX.Y.Z` mirror (below) |
| SQLite | `www.sqlite.org/2026/sqlite-autoconf-3540100.tar.gz` | the mirror |
| zlib | `git+https://github.com/allyourcodebase/zlib#d3b5519d3b73...` | the mirror |
| curl's own packages - allyourcodebase's zlib, zstd, openssl, mbedtls and boringssl, and what those pull in (OpenSSL's source, nasm, patch, googletest) - which `--fetch=all` fetches though no build compiles one (Crane links its own zlib, BoringSSL and Mbed TLS) | curl's build.zig.zon | the mirror |
| V8 15.7.112.43 with ICU (Chrome 157) | `jsengines/v8/15.7.112.43-icu` on each host, `~/crane-release-assets/v8/15.7.112.43/<target>-static` on the release hosts; built by [`scripts/build-v8-15.7.sh`](../scripts/build-v8-15.7.sh) from tag 15.7.112.43 (`307108153d1e`), depot_tools pinned at `c4cdaeebba9b` | crane-casa/crane release `v8-prebuilt-15.7.112.43`, frozen: `build-v8.yml` refuses to replace an asset, so a rebuild is a new tag |
| Zig 0.17.1-dev+77c319a0f0 | [`tools/zig_toolchain.zig`](../tools/zig_toolchain.zig), `~/crane-toolchains/zig-0.17.1-dev+77c319a0f0` | crane-casa/crane release `toolchain-zig-0.17.1-dev.77c319a0f0`, frozen the same way (`build-zig-toolchain.yml`) |
| WPT (Crane's fork, tests only) | the `tests/wpt` gitlink | tag `crane-X.Y.Z` on crane-casa/wpt |
| sentry-cli 3.8.2 | [`tools/release/sentry.zig`](../tools/release/sentry.zig) (URL and SHA-256) | its SHA-256; a missing release fails the upload, never the build |
| CI | `.github/actions/setup-zig-pinned`, `setup-v8-prebuilt` (the two releases above) | the frozen releases |
| crane-www | its own repository | tag `vX.Y.Z` at the commit that publishes the release page |

Every archive ships `LICENSE` and `THIRD_PARTY_NOTICES.md`, which holds the copyright lines and full license text of everything a release compiles in or links; [`tools/release/notices.zig`](../tools/release/notices.zig) lists it, and `tests/release/notices_test.zig` fails when a build.zig.zon package is in neither its linked nor its not-linked list, or an entry or a license text is missing. What V8's archives bundle is not listed by hand: the V8 build script's `licenses` step ([`scripts/build-v8-15.7.sh`](../scripts/build-v8-15.7.sh), its "LICENSES" header) writes `LICENSES.txt` beside the archives - each component, its version, its license and the full text of its license files, from d8's link and GN's graph of the archives' targets - and Crane commits it as [`tools/release/engine_licenses.txt`](../tools/release/engine_licenses.txt); the same test fails when a component it lists is claimed by no notices entry (`notices.zig`, an entry's `.v8`), when the entry does not state the component's version, or when the component's license files carry none of the entry's licenses (GitHub #493). The 15.7.112.43 manifest was written without a rebuild, from the published `v8-prebuilt-15.7.112.43` archives' `args.gn` and `d8-link-inputs.txt` and the V8 checkout (`LICENSE_ARGS`, `LICENSE_LINK_INPUTS`); a V8 update runs the step (`all` does), copies its `LICENSES.txt` to `tools/release/engine_licenses.txt`, and changes the notices until the test passes. A new dependency, or a Rust toolchain update that bundles a new component, updates both before it ships.

Host packages the release hosts need (llvm-objcopy 21, qemu-user and Ubuntu's libc6-arm64-cross on Linux; Xcode's tools and Rosetta 2 on macOS) are in [Release host prerequisites](#release-host-prerequisites).

**The commands**, run by main from a checkout of `<sha>` (`gh` authenticated with write access to the crane-casa repositories):

```bash
V=X.Y.Z SHA=<sha>
# 1. The forks: a lightweight tag at the commit each pin names, read from build.zig.zon at <sha>.
for fork in curl nghttp2; do
  pin=$(git show $SHA:build.zig.zon | sed -n "s|.*github.com/crane-casa/$fork#\([0-9a-f]\{40\}\).*|\1|p")
  [ ${#pin} = 40 ] || { echo "no $fork pin in build.zig.zon"; break; }
  gh api repos/crane-casa/$fork/git/refs -f ref=refs/tags/crane-$V -f sha=$pin
done
gh api repos/crane-casa/wpt/git/refs -f ref=refs/tags/crane-$V -f sha=$(git ls-tree $SHA tests/wpt | awk '{print $3}')

# 2. The mirror: every package a build of <sha> fetches, lazy ones included, as
#    the global cache holds it, one tarball per package named by its hash
#    (on a Linux pool host, in a checkout of <sha>), the package directory empty too, so
#    every package comes from the network (GitHub #230's proof ran with both empty):
export ZIG_GLOBAL_CACHE_DIR=$(mktemp -d) ZIG_LOCAL_PKG_DIR=$(mktemp -d)
zig build --fetch=all -j2
#    It exits 0: any failed package is a real gap, stop. (Until GitHub #230 it exited 1 on the
#    curl fork's lazy brotli package, whose github.com/hexops/brotli is gone; the fork dropped
#    it at e3e1c4a9cfc9. At that pin it fetched 27 packages.)
#    Zig 0.17's global cache keeps each package as the FILE p/<hash>.tar.gz (the extracted
#    trees go to the project's zig-pkg/), so the mirror is those files, copied unchanged:
mkdir -p deps && cp "$ZIG_GLOBAL_CACHE_DIR"/p/*.tar.gz deps/
#    Each tarball must give back its own hash (an empty cache each time):
for f in deps/*.tar.gz; do h=$(basename "$f" .tar.gz); got=$(ZIG_GLOBAL_CACHE_DIR=$(mktemp -d) zig fetch "$f"); [ "$got" = "$h" ] || echo "MISMATCH $f: $got"; done
(cd deps && sha256sum *.tar.gz > SHA256SUMS)
gh release create deps-v$V deps/*.tar.gz deps/SHA256SUMS --repo crane-casa/crane --target $SHA \
  --title "Crane $V dependencies" --latest=false \
  --notes "The packages Crane $V's build fetches, one per content hash, for a rebuild after an upstream URL is gone: copy them unchanged into \$ZIG_GLOBAL_CACHE_DIR/p/ (never zig fetch <asset>, which stores each one directory too deep; docs/releasing.md)."

# 3. The frozen releases: present, and the release hosts' V8 the published one.
gh release view v8-prebuilt-15.7.112.43 --repo crane-casa/crane --json assets -q '.assets[].name'
gh release view toolchain-zig-0.17.1-dev.77c319a0f0 --repo crane-casa/crane --json assets -q '.assets[].name'
#    On each release host, per <target>-static archive: its SHA256SUMS passes, and is the one
#    inside the published v8-15.7.112.43-<target>-static.tar.gz.
(cd ~/crane-release-assets/v8/15.7.112.43/<target>-static && sha256sum -c SHA256SUMS >/dev/null && sha256sum SHA256SUMS)
```

**Rebuilding from tags alone** (a patch release, after an upstream is gone): download the `deps-vX.Y.Z` assets (`gh release download deps-vX.Y.Z --repo crane-casa/crane`), check them (`sha256sum -c SHA256SUMS`) and copy them unchanged into the build's global cache (`mkdir -p "$ZIG_GLOBAL_CACHE_DIR/p" && cp *.tar.gz "$ZIG_GLOBAL_CACHE_DIR/p/"`). Never `zig fetch <asset>`: Zig 0.17 stores a local tarball one directory too deep, and the build then rejects every package it holds with a hash mismatch (the 0.1.0 mirror's proof, 2026-12-15: with the copied cache and the network cut by a dead proxy, every package resolved and the build configured). Then the forks resolve by their `crane-X.Y.Z` tags' commits, V8 from `v8-prebuilt-15.7.112.43` (`.github/actions/setup-v8-prebuilt`), Zig from `toolchain-zig-0.17.1-dev.77c319a0f0` (`.github/actions/setup-zig-pinned`): nothing reaches a third-party host.

## Branches and tags

- The release branch `X.Y` (`0.1`), from the release commit; patch releases are cut from it.
- The release tag `vX.Y.Z`, annotated, on the branch's commit. The library's release `libcrane-vX.Y.Z` is created by the release tool at the same commit.
- A patch release `vX.Y.N` is a commit on `X.Y`: fixes are cherry-picked from main (`git cherry-pick -x`), the zon's version bumped to `X.Y.N` in the same branch, gated as main is, then tagged.

```bash
git fetch origin && git checkout --detach $SHA
git branch X.Y $SHA && git push origin X.Y
git tag -a vX.Y.Z -m "Crane X.Y.Z" $SHA && git push origin vX.Y.Z
```

## Building and publishing

The release runs on the Linux release host (linux-1), building the Linux targets there and the macOS targets on **the macOS signing host, macos-2** (its release keychain signs them: [Signing](#signing)). It holds both hosts' window queues as the nightly does, so run it outside the daily Linux round (linux-1, 4:00 to about 7:00 AM) and the 2:30 AM build.

```bash
# On linux-1. The tool, built from the release commit into its own prefix (never the nightly's):
export TZ=America/New_York PATH="$HOME/crane-bin:$HOME/.local/bin:/usr/local/bin:/usr/bin:/bin"
export CRANE_RELEASE_ZIG="$HOME/crane-bin/zig" CRANE_RELEASE_ROOT=/opt/crane CRANE_MAC_HOST=macos-2.local
git -C /opt/crane/src fetch --depth 1 origin $SHA && git -C /opt/crane/src reset --hard FETCH_HEAD
(cd /opt/crane/src && zig build release-tool -j2 --cache-dir "$HOME/crane-release-assets/caches/release-tool" --prefix "$HOME/crane-release-assets/tool-release" --summary line)
T="$HOME/crane-release-assets/tool-release/bin/crane_release"

# The signing host, alone (seconds; the release and its dry run run the same check first):
"$T" mac-check
# A dry run before the tag is pushed (it may run before; it publishes nothing):
"$T" release vX.Y.Z --commit=$SHA --dry-run
# The release, after `git push origin vX.Y.Z`:
"$T" release vX.Y.Z --commit=$SHA
```

What it does (the nightly's run, `publishRun` in main.zig): it refuses a tag whose version is not build.zig.zon's at `<sha>`, or that origin's tag does not name `<sha>`; before anything builds it asks the signing host (`CRANE_MAC_HOST`, one ssh call: `checkSigningHost`, GitHub #494) for what a macOS release host needs ([Release host prerequisites](#release-host-prerequisites), Rosetta 2 among it) and what signing needs - the release keychain and its password file, one valid Developer ID Application identity in it (or the one `~/.crane-release/identity` names), the notarytool profile answering `notarytool history` - and refuses, naming each thing missing, as it does when a nightly or dry run holds that host (the two would share its release root's checkout); builds the four targets as `crane` (`-Dchannel=release -Dcrane-version=X.Y.Z -Dcrane-git-sha=<sha>`), each checked for its linkage and floors, smoke-run, and on macOS signed, notarized and smoke-run again; packages and scans each asset; runs the package check (crane-lib fetched by URL and hash, its Zig and C consumers print `ran 42`); uploads the debug files to Sentry and archives them (a release's are never pruned); then publishes:

- **`vX.Y.Z`, "Crane X.Y.Z"**, the latest release (never a pre-release): `crane-vX.Y.Z-<target>.tar.gz`, `crane-vX.Y.Z-<target>-symbols.tar.gz` for each of linux-x86_64, linux-arm64, macos-arm64 and macos-x86_64, `crane-vX.Y.Z-macos-<arch>.notary.json` (Apple's notarization logs), `SHA256SUMS.txt` (the tarballs), and its notes: the assets with how each was checked, the install line pinned to the tag, and "Changes since" the previous release (`changes.previousRelease`) - for the first release, a pointer to its CHANGELOG.md section instead.
- **`libcrane-vX.Y.Z`, "libcrane X.Y.Z"**: `libcrane-vX.Y.Z-<target>.tar.gz` and its `SHA256SUMS.txt`, never marked latest.

Neither is pruned: retention deletes `nightly-*` tags only ([`tools/release/retention.zig`](../tools/release/retention.zig)). The installer's default is the newest `vX.Y.Z` that GitHub does not mark a pre-release (from its releases API; its feed fallback cannot tell).

## Signing

A release's macOS program is signed with the Developer ID and notarized ([ruling rel01-3]); nightlies are not, and signing never blocks a nightly. [`tools/release/signing.zig`](../tools/release/signing.zig) holds the steps, which `build-target` runs on the macOS host for a release's macOS target, after its smoke and before its archive is written (so the tarball and `SHA256SUMS.txt` hold the signed program):

1. **Unlock** the release keychain, `~/Library/Keychains/crane-release.keychain-db`, with the password in `~/.crane-release/keychain.pass` (mode 600), through `security -i` on its standard input: the password is never on a command line or in a log.
2. **Sign** the one Mach-O, `bin/crane` (`lib/libcrane.a` is a static archive and the `.dSYM` is debug information; neither is signed): `codesign --force --options runtime --timestamp --entitlements tools/release/crane.entitlements --keychain <keychain> --sign "Developer ID Application" bin/crane`. The hardened runtime is what notarization requires; [`crane.entitlements`](../tools/release/crane.entitlements) holds `com.apple.security.cs.allow-jit`, without which V8 cannot map its generated code under it. The identity is named, never read; a keychain with more than one Developer ID names the one to use by its SHA-1 in `~/.crane-release/identity`.
3. **Notarize**: `ditto -c -k --keepParent bin/crane <zip>`, then `xcrun notarytool submit <zip> --keychain-profile crane-notary --keychain <keychain> --wait --output-format json`. Anything but `Accepted` fails the target; `notarytool log` writes Apple's log, published as `crane-vX.Y.Z-<target>.notary.json`. A program outside an app bundle cannot carry a stapled ticket (stapling works on apps, disk images and installer packages), so Gatekeeper checks it online the first time it runs.
4. **Check** it as a user's Mac will: `codesign --verify --strict`, `codesign -dvv` showing a Developer ID Application authority, the runtime flag and a timestamp, and `spctl -a -vv -t open --context context:primary-signature` answering `accepted` with `source=Notarized Developer ID`. The smoke then runs again, on the signed program. A release refuses a macOS program that is not signed and notarized (`signing.gate`).

**The signing host (macos-2) holds**, set up once by the account holder with `tmp/remote/macos-signing-setup.sh`, nothing of it in this repository, a log or a message (`crane_release mac-check` checks it: it unlocks the keychain the way signing does, the password from its file into `security -i`'s standard input, and logs only verdicts):

- the keychain above, holding the **Developer ID Application** certificate and its private key, and Apple's **Developer ID G2 intermediate** and **DeveloperIDCA** certificates - without the intermediates the identity is invalid there (`security find-identity -v -p codesigning <keychain>` lists it as valid only with them);
- the notarytool credentials `crane-notary` in that keychain, an App Store Connect API key (`xcrun notarytool store-credentials crane-notary --key <AuthKey_ID.p8> --key-id <id> --issuer <issuer> --keychain <keychain>`);
- the release root `/opt/crane`, the macOS V8 archives and `sentry-dsn`, as any macOS release host ([Release host prerequisites](#release-host-prerequisites)).

**Renewing the certificate.** A Developer ID Application certificate is valid five years; programs signed with a timestamp stay valid after it expires, but nothing new can be signed. Before it expires, the account holder creates a new one (Apple Developer, Certificates, "Developer ID Application"), imports it with its key into the release keychain (`security import <cert.p12> -k <keychain> -T /usr/bin/codesign`, then `security set-key-partition-list -S apple-tool:,apple: -k "$(cat ~/.crane-release/keychain.pass)" <keychain>` so codesign uses it without a prompt), removes the old identity (or names the new one's SHA-1 in `~/.crane-release/identity`), and checks with a release dry run (`--dry-run` signs and notarizes too).

**Rotating the API key.** Create a new App Store Connect API key (Users and Access, Integrations, Team Keys; the Developer role suffices), store it under the same profile name (`xcrun notarytool store-credentials crane-notary ...` replaces it), check with `xcrun notarytool history --keychain-profile crane-notary --keychain <keychain>`, then revoke the old key. Rotate at once if the `.p8` file may have been exposed.

## Verifying a release

From the published assets, on machines with nothing of Crane on them: no toolchain, no caches, no `~/.crane`.

**macOS** (a new user account on a Mac that did not build it - System Settings, Users & Groups - Apple silicon, and an Intel Mac or Rosetta for macos-x86_64):

```bash
curl -fsSL https://raw.githubusercontent.com/crane-casa/crane/main/install | bash -s -- --components=cli,lib,symbols --crash-reports=off
~/.local/bin/crane --version                                    # crane X.Y.Z (<sha9>)
~/.local/bin/crane 'data:text/html,<script>console.log("ran", 6*7)</script>' --remote-debugging-port=0 --mcp-port=0
                                                                # prints [console.log] ran 42; Ctrl-C stops it
codesign --verify --strict --verbose=2 ~/.crane/release/current/bin/crane
spctl -a -vv -t open --context context:primary-signature ~/.crane/release/current/bin/crane
                                                                # accepted, source=Notarized Developer ID
# A browser download: Safari, the macos-arm64 asset, then run its bin/crane from Finder's
# extracted folder - Gatekeeper opens it with no warning.
```

**Linux** (a container with nothing of Crane or Zig: Ubuntu 20.04 is the glibc 2.31 floor):

```bash
docker run --rm -it ubuntu:20.04 bash -c '
  apt-get update -qq && apt-get install -y -qq curl ca-certificates >/dev/null &&
  curl -fsSL https://raw.githubusercontent.com/crane-casa/crane/main/install | bash -s -- --components=cli,lib,symbols --crash-reports=off &&
  ~/.local/bin/crane --version &&
  timeout -s INT 20 ~/.local/bin/crane "data:text/html,<script>console.log(\"ran\", 6*7)</script>" --remote-debugging-port=0 --mcp-port=0 | grep "ran 42"'
```

(and `--platform linux/arm64` on an arm64 host for linux-arm64). Both also: `sha256sum -c` of a hand download against `SHA256SUMS.txt`, and a C program linked against the library asset as [docs/embedding.md, "Embedding Crane from C"](embedding.md#embedding-crane-from-c) shows, printing `ran 42`.

## README, CHANGELOG and crane-www

- README.md and CHANGELOG.md carry `{{RELEASE_DATE}}`, `{{GEN_*}}`, `{{LP_*}}` and `{{PERF_*}}` placeholders, for the generation, the Lightpanda comparison and the performance round measured at the release commit ([Preconditions](#preconditions)); main fills them in the final docs commit before tagging, and `grep -rn '{{' README.md CHANGELOG.md` prints nothing after.
- crane-www (`~/projects/crane-www`, its own repository; its README and DESIGN.md say how): the release is drafted on its `release-X.Y` branch with the same placeholders; main fills them, checks `grep -rn '{{' index.html get-started releases sitemap.xml` prints nothing, merges it and publishes the site after the GitHub release exists (its links name the tags), then tags it `vX.Y.Z`.

## After the release

- **Main's next version** ([ruling rel01-2] R3): on main, build.zig.zon's `.version = "0.2.0-dev"` (the one edit; `zig build test` runs the lint), merged as any change.
- **GitHub housekeeping**, with `gh` as an owner of crane-casa/crane:

```bash
R=repos/crane-casa/crane
# Close the milestone and open the next patch milestone.
N=$(gh api "$R/milestones?state=all" -q '.[] | select(.title=="X.Y") | .number')
gh api -X PATCH "$R/milestones/$N" -f state=closed
gh api "$R/milestones" -f title=X.Y.1 -f description="Patch releases of X.Y, from the X.Y branch"
# Protect the release branch: changes only through pull requests, no force-push or deletion.
gh api -X PUT "$R/branches/X.Y/protection" --input - <<'JSON'
{"required_status_checks": null, "enforce_admins": true,
 "required_pull_request_reviews": {"required_approving_review_count": 0},
 "restrictions": null, "allow_force_pushes": false, "allow_deletions": false}
JSON
# Private vulnerability reporting, which SECURITY.md points to.
gh api -X PUT "$R/private-vulnerability-reporting"
```

The protection asks for no approving review (`required_approving_review_count: 0`, as main applied to `0.1` on 2026-12-15): with one maintainer, `enforce_admins` plus one required approval would block every patch release, since GitHub never lets an author approve their own pull request.

## Patch releases

**There are no patch releases for now** (the user, 2026-12-16 10:10 AM ET: "until I say differently I don't want us to do patch releases of versions ... we're going to focus on the next version for bug fixes rather than intermediate patch releases"). A bug found in a released version, crashes included, is fixed on main and ships in the next minor version; its issue goes in that version's milestone, never an `X.Y.N` one. The steps below stay for when patch releases resume.

1. Cherry-pick each fix from main onto `X.Y` (`git cherry-pick -x <commit>`), as a pull request into the protected branch; nothing new, nothing that changes a dependency pin unless that is the fix.
2. In the same branch, bump build.zig.zon to `X.Y.N` - the one edit.
3. Gate the branch's head as main is gated (native gates on both OSes, the release smoke; a WPT A/B against the previous release's commit for the fixes' directories).
4. Tag `vX.Y.N`, then [Dependencies](#dependencies-and-their-tags) (only a changed pin needs a new tag or mirror) and [Building and publishing](#building-and-publishing) with `vX.Y.N` - its notes' "Changes since" is from `vX.Y.(N-1)`.
5. [Verify](#verifying-a-release), and close the `X.Y.N` milestone.

## Rolling back

- **Before the GitHub release is published** (a failed target, a refused signature): nothing was published; fix, and run again. Delete the tag only when the fix needs another commit: `git push origin :refs/tags/vX.Y.Z` and `git tag -d vX.Y.Z`, then tag the new commit.
- **After publishing**, a bad release is never replaced in place: its assets and tag stay (a SHA-256 users already checked must keep naming those bytes). Mark it so on GitHub (`gh release edit vX.Y.Z --repo crane-casa/crane --prerelease --latest=false` takes it out of the installer's default, which then installs the previous release; say why in its notes), and publish the fix as `vX.Y.(Z+1)`. A user goes back with the installer: `--rollback`, or `--version v<previous>`.
- A crane-www page goes back with a revert in its repository.

## Reference

### Channels

A build is for one channel, `-Dchannel=release|nightly` (default `release`; [`tools/crane_channel.zig`](../tools/crane_channel.zig)). The nightly tool passes `-Dchannel=nightly`. The channels install side by side, as Chrome and Chrome Canary do, so everything two installs could share has a name per channel:

| | release | nightly |
| :--- | :--- | :--- |
| binary (without its debug information: its `.dSYM` or `.debug` is the `-symbols` asset) | `bin/crane` | `bin/crane-nightly` |
| the C ABI library's release | `libcrane-vX.Y.Z` | `libcrane-nightly-YYYY-MM-DD` |
| `--version` and the startup banner | `crane 0.1.0 (<commit>)` | `crane-nightly 2026-12-03 (<commit>)` |
| default profile directory name (macOS / XDG) | `Crane` / `crane` | `Crane Nightly` / `crane-nightly` |

The channel is fixed when the binary is built, never read from the name it was started by. The engine's startup snapshot is built into the binary and into `libcrane.a` (GitHub #211): the V8 adapter embeds the blob its generator wrote for the build's target - natively, or under Rosetta 2 or qemu-user for another architecture of the build machine's OS - and `browser` process.zig starts from it (`own_snapshot`). So a copied, moved or linked binary starts with it, and no asset ships a snapshot file; a target whose generator the build machine cannot run (another OS) carries none, and says why when it starts. The release smoke fails a program whose output says "starting without a snapshot" (`tools/release/smoke.zig`). The `snapshot` build step still writes the file, `zig-out/bin/crane_snapshot.bin`, for a host that passes one explicitly (`snapshot_path`, an override). The CLI keeps no profile on disk unless `--user-data-dir` names one; the default directory names are what a host gets from `platform.defaultDataDirectory`.

The one-line installer at the repository's root ([`install`](../install)) installs the newest release, or with `--channel nightly` the newest nightly, each channel in its own `~/.crane/<channel>/<tag>/`; `tests/release/install_test.zig` runs it against fixture releases, its menu on a pseudo-terminal (`script(1)`), and `tests/release/install_logo_test.zig` holds its mark to crane-www's (GitHub #215). It reads the three assets above as the release tool publishes them and puts them in one directory per nightly, `~/.crane/nightly/<tag>/`, so `current`, `previous`, `--rollback` and `--uninstall` cover every part:

| part | from | into `<tag>/` |
| :--- | :--- | :--- |
| program (`cli`) | `crane-<tag>-<target>.tar.gz` (the nightly's release, its `SHA256SUMS.txt`) | `bin/crane-nightly` (its snapshot inside); linked as `~/.local/bin/crane-nightly` |
| debug symbols (`symbols`) | `crane-<tag>-<target>-symbols.tar.gz` (the same release and sums) | `bin/crane-nightly.dSYM` or `bin/crane-nightly.debug`, beside the program, where `std.debug` looks |
| library (`lib`) | `libcrane-<tag>-<target>.tar.gz` (the `libcrane-<tag>` release, its own `SHA256SUMS.txt`) | `lib/libcrane.a` (its snapshot inside), `lib/crane-link.txt`, `include/crane.h`, and `lib/pkgconfig/crane.pc`, which the installer writes from `crane-link.txt` |

A change to these asset names or layouts is a change to the installer too. On a terminal the installer's menu chooses the parts; `--components=cli,lib,symbols` (or `--cli`, `--lib`, `--symbols`) chooses them for CI and Docker; with neither, and no terminal for the menu, it installs nothing and prints the flags.

### The release notes

The "## Changes since <previous>" section is built at publish time ([`tools/release/changes.zig`](../tools/release/changes.zig), `render`) from the first-parent commits of the window, and the notes are the merge commits' own trailers, written by the integrator at merge time ([docs/agents/working-on-crane.md](agents/working-on-crane.md), "The release note on every merge"):

```
Release-note-category: New|Breaking|Performance|Correctness|Fixes|Internal
Release-note: **Short bold lead** (#123): one plain sentence a user can read.
 - or sub-bullets, each on a line that starts with a space
```

- Keys are read in any case, at the start of a line; a note's continuation lines start with a space or tab, and a blank line or any other line ends it. The first line is the entry's bullet (a leading `- ` is dropped); the other lines are de-indented by their common indent and printed under it. A `Release-note` belongs to the `Release-note-category` line before it, and a message may carry several of each.
- The section prints a heading per category that has an entry, in the order New, Breaking, Performance, Correctness, Fixes; then "### Other changes" (below); then "### Issues closed" and the Full diff line, as before. Entries run in merge order, oldest first. Entries of one category whose first lines are identical are one entry, their other lines in merge order: a lane that merges in batches gives each the same lead and each its own sub-bullets.
- `Internal` leaves a merge out and takes no note. A category with no `Release-note`, a `Release-note` before any category, an unknown category, an empty note or an `Internal` with a note makes the trailers unusable.
- **The public-text guard** is the one that cleans commit subjects (`changes.leaks`): no lane name, ruling id, host, local path, queue number, warm slot or process word, and no note line that starts with `#`. A note that fails it is **refused at publish**: it is never printed, and its merge falls back as an untrailered one.
- **A merge with no usable trailer** (every merge before 2026-12-17, and any the integrator forgets) falls back to its cleaned subject under "### Other changes", and the publish step prints `WARNING release notes: commit <sha> (<subject>): <why>` for each one in the nightly's log, so a gap is never silently flat. A direct commit that cleans to tooling (docs, tests, merge-gate and the like) is left out without a warning.
- A window with no trailer at all still asks the written-summary seam (`prose.zig`, the model on OpenRouter) for the summary above the lines, as before; one trailered merge turns the seam off for that nightly. The seam stays only for those old windows.
- **The check before a merge**: `merge_gate --check-message=<file>` on the drafted merge message (tools/merge_gate.zig). It uses `changes.checkMessage`, the code the publish step runs.

### Release host prerequisites

- **macOS (the nightly's Mac, macos-1, the signing host, macos-2, and any Mac a dry run takes):** Xcode (the system `cc`, `codesign`, `xcrun notarytool`; the library consumer links with the system's `cc`), and **Rosetta 2** (`softwareupdate --install-rosetta --agree-to-license`): the macos-x86_64 target runs its x86_64 snapshot generator and its smoke under it, and without it that target fails minutes in (`InvalidExe`; `arch -x86_64 /usr/bin/true` answers "Bad CPU type in executable"; the 0.1.0 dry run, 2026-12-15). Every dry-run Mac probe and the release's own check ask for it (`nightly_hold.macProbeScript`); the release asks the signing host for its keychain, identity and notary profile too ([Signing](#signing)).
- **Linux (the nightly's host, linux-1, and any Linux host that takes it over):** `qemu-user` and Ubuntu's `libc6-arm64-cross` (the linux-arm64 smoke and library consumer run under `qemu-aarch64 -L`), and `llvm-objcopy` of LLVM 21 on PATH (Ubuntu: `llvm-21`/`llvm`), which strips the program into its `.debug` file. The tool reads `llvm-objcopy --version` and fails the target if it is missing or of another major version (`tools/release/targets.zig` `llvm_objcopy_major`), so moving to another LLVM is a change made there. GNU objcopy cannot read the aarch64 binary and the pinned toolchain's `zig objcopy` cannot strip these (12-07).
- **Network:** a cold build fetches its packages from GitHub only. BoringSSL's source, which boringssl.googlesource.com makes on demand (a 503 there failed a cold build on 2026-12-07), comes from a byte-for-byte mirror, the release asset https://github.com/crane-casa/boringssl/releases/tag/source-5b83e5d1abf0, with the same content hash (GitHub #209). A new BoringSSL pin gets its own mirrored asset the same way: download googlesource's `+archive/<commit>.tar.gz` into an empty directory, upload it unchanged to a `source-<short commit>` release of that fork, and check that `zig fetch <asset URL>` into an empty global cache prints the hash `zig fetch` gives for googlesource's URL before build.zig.zon names it.
- **Both release hosts:** `~/crane-release-assets/sentry-dsn` (the DSN built into the binary); on the Linux host also `sentry-auth-token` (an organization token, owner-only) and `sentry-project` (`<org>/<project>`), which the nightly's debug-file upload reads before it publishes anything.

### Dry runs keep their assets apart

`crane_release nightly --dry-run [--commit=<sha>]` builds, checks and uploads debug files exactly as the nightly does, and publishes nothing. It is dated like the nightly of its day, so it keeps its local assets under `~/crane-release-assets/builds/dryrun/` and `symbols/dryrun/`, which each dry run empties first, never in the nightly's `builds/<tag>/` or `symbols/<tag>/` (`tools/release/package.zig` `localDirs`). It holds the window queues of the hosts it builds on as the nightly does, but under its own name, `nightly-dryrun`, with the reason `dryrun/<tag>: a dry run builds here (nothing is published)` and a 4-hour lease (`tools/release/nightly_hold.zig`): it runs outside the systemd unit, so no ExecStopPost releases its holds if it dies, and a lease it outlives is not renewed - the hold lapses and the keeper raises an ALERT. The nightly's and a dry run's holds never release each other. 3a's dry run on 2026-12-07 moved its files over that night's `builds/nightly-2026-12-07` and `symbols/nightly-2026-12-07`: those local copies are the dry run's (commit 30e293db3), not the published nightly's, whose GitHub assets are intact.

### Dry runs take whichever hosts are free

The user decided this on 2026-12-09 ("go 1+2"; lane drain1). Before, a dry run held linux-1 and macos-1.local. On 12-09, snap1's dry run waited about 5 hours behind the nightly and other windows.

- **The Linux host.** `crane-pool.sh dryrun <mirror> --commit <full sha>` queues the dry run as a short window on the Linux pool host where a window queued now starts first, by its keeper's `crane-wq.sh waits`.
  - Only a host that can build the release counts: the release root, the three Sentry files and sentry-cli, the Linux V8 archives, llvm-objcopy 21 and the arm64 emulator. When none can, the command refuses and says what each host lacks.
  - The window runs `tmp/remote/release-dryrun.sh <sha>`, which builds the tool from the commit into `~/crane-release-assets/tool-dryrun` and runs it.
- **The Mac.** With `CRANE_MAC_HOSTS` set (the pool's macOS hosts, which `dryrun` passes), `nightly --dry-run` probes each Mac at its start: the release root writable, the pinned Zig, `sentry-dsn`, both macOS V8 archives, a C compiler, Rosetta 2 (GitHub #494), and its window queue's `waits`.
  - It builds the macOS targets on the ready Mac that no nightly or other dry run holds and whose running window ends first. A tie goes away from the nightly's own Mac.
  - Queued windows do not count: the dry run's hold stops any drain there, so its builds wait only for the running window.
  - When no Mac can take it, the dry run stops at once and names each Mac's reason (`tools/release/nightly_hold.zig` `chooseMac`).
  - It holds only those two hosts, under `nightly-dryrun`.
- **The nightly is unchanged.** It keeps linux-1, macos-1.local (`CRANE_MAC_HOST`), its timer and the CI runner, and it ignores `CRANE_MAC_HOSTS`.
- **A dry run prepares the release root as the nightly does.** It makes the `zig-lib` and `v8` links and the caches (`tools/release/targets.zig` `prepareRoot`). Until 2026-12-09 a dry run only named them, so the first dry run on a fresh root would have found neither.
- **The hosts that can take one**, set up on 2026-12-09:
  - Linux: linux-1, and linux-2 (root made `/opt/crane`; its Sentry files and sentry-cli were copied from linux-1, host to host, mode 0600).
  - macOS: macos-1.local, and macos-2 (root made `/opt/crane`; its V8 archives and `sentry-dsn` were copied from macos-1.local).
  - A new host needs the same: the release root `sudo install -d -o $USER /opt/crane`, then the files above.

### No build machine's path in a published file

Every target is built under the release root (`/opt/crane`: the checkout, Zig's lib directory and the caches, `tools/release/targets.zig` `Root`), so the paths its DWARF records (comp_dir, the line table's directories) and its C sources' `__FILE__` strings name `/opt/crane/...`; Sentry shows them in every symbolicated frame, and the `-symbols` asset is public. `build-target` scans every file of each asset - the program, its symbols, the library - for the build machine's home, its user name and the pool's own directory names (`tools/release/scan.zig` `forbidden`), and refuses an asset that holds one; `crane_release scan <asset>...` runs the same scan by hand. The 2026-12-08 dry run's 12 assets held none, and its crash reports showed `/opt/crane/src/tools/crane.zig`. A build from a home directory, outside the flow, names that home in every frame.

### Which check a crash's panic call stands for: `panic-sites`

A ReleaseSafe crash in Zig's own safety checks often names no check: LLVM tail-merges a function's identical noreturn panic calls, so several checks branch to one call whose DWARF line is 0 (the 12-06 macos-arm64 crash: four branches into one `bl FullPanic.reachedUnreachable`; Zig has no `nomerge` for them, codeberg.org/ziglang/zig/issues/37915; Crane's own checks in `src/base/invariant.zig` avoid it by giving each site a callee of its own). On the release host, `crane_release panic-sites [--dry-run] <tag> <target> <offset>` takes the frame's module offset (a crash report's `instruction_addr`, or a crash log entry's `Frames:` line), unpacks that nightly's program and debug file from `~/crane-release-assets/builds/<tag>/` and `symbols/<tag>/` (a dry run's from `builds/dryrun/<tag>/` and `symbols/dryrun/<tag>/` with `--dry-run`), and prints the frame's block and every branch into it with each branch's source line and inline chain - the candidate checks. It needs LLVM's `llvm-dwarfdump`, `llvm-objdump` and `llvm-symbolizer` on PATH (LLVM 21, as for `llvm-objcopy`).
