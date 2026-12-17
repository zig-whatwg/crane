# Building Crane from source

Targets: macOS (arm64, x86_64) and Linux (x86_64, arm64).

> [!WARNING]
> **Never run a bare `zig build`.** Name a step and pass `-j2` (`zig build crane -j2`): a bare build compiles about nineteen artifacts at once, each analysing the whole tree at ~6 GB of memory.

## Requirements

| Requirement | |
| :--- | :--- |
| **Zig `0.17.1-dev+77c319a0f0`** | The 0.17.x branch at `77c319a0f00a`; `build.zig` refuses any other Zig by name ([`tools/zig_toolchain.zig`](../tools/zig_toolchain.zig)), 0.17.0 included (ziglang/zig#37061, #37142). Builds for all four targets are on the [`toolchain-zig-0.17.1-dev.77c319a0f0`](https://github.com/crane-casa/crane/releases/tag/toolchain-zig-0.17.1-dev.77c319a0f0) pre-release. |
| **V8 15.7.112.43 with ICU** | Built against Chromium's hardened `libc++`; a system or Homebrew V8 will not link. See [Getting V8](#getting-v8). |
| **Python 3** | For the WPT server and for building V8 from source. |

## Set up with an AI agent

Paste this prompt into a coding agent (Claude Code, Codex, Cursor, ...) running on the machine that will build Crane. It clones the repository, installs the pinned Zig and the prebuilt V8, builds the release CLI and checks it runs.

```text
Set up a local build of Crane (https://github.com/crane-casa/crane) on this machine. Follow these steps in order, run every command yourself, and stop at the first failure.

1. Detect the platform. Map it to two names:
   - macOS arm64: ZIG_TARGET=aarch64-macos, V8_TARGET=macos-arm64
   - macOS x86_64: ZIG_TARGET=x86_64-macos, V8_TARGET=macos-x86_64
   - Linux arm64: ZIG_TARGET=aarch64-linux, V8_TARGET=linux-arm64
   - Linux x86_64: ZIG_TARGET=x86_64-linux, V8_TARGET=linux-x86_64
   Any other platform is unsupported: stop and say so.

2. Check the prerequisites: git, curl, tar, xz, python3, and about 20 GB of free disk. On macOS, also the Xcode Command Line Tools (`xcode-select -p`; if missing, run `xcode-select --install` and wait for it). Ask me before installing anything that is missing.

3. Clone the repository and work inside it:
   git clone https://github.com/crane-casa/crane.git && cd crane
   Do not fetch the tests/wpt submodule; the build does not need it.

4. Install the pinned Zig, 0.17.1-dev+77c319a0f0. No other Zig works: build.zig refuses it by name.
   - From the GitHub release `toolchain-zig-0.17.1-dev.77c319a0f0` of crane-casa/crane, download `zig-$ZIG_TARGET-0.17.1-dev.77c319a0f0.tar.xz` and `SHA256SUMS`.
   - Verify the checksum (`shasum -a 256 -c --ignore-missing SHA256SUMS` on macOS, `sha256sum -c --ignore-missing SHA256SUMS` on Linux).
   - Unpack it under ~/.local/share/crane/toolchains/. Call the binary by its absolute path, `<that dir>/zig-$ZIG_TARGET-0.17.1-dev.77c319a0f0/bin/zig`, for every command below; it is ZIG from here on.
   - Check that `$ZIG version` prints exactly `0.17.1-dev+77c319a0f0`.

5. Install V8 15.7.112.43, prebuilt. A system or Homebrew V8 will not link.
   - From the GitHub release `v8-prebuilt-15.7.112.43`, download `v8-15.7.112.43-$V8_TARGET-static.tar.gz` and `SHA256SUMS`, and verify the checksum as in step 4.
   - Unpack it into jsengines/v8/ in the clone, then rename the directory to Crane's default V8 location (jsengines/v8/ is gitignored):
     mkdir -p jsengines/v8
     tar -xzf v8-15.7.112.43-$V8_TARGET-static.tar.gz -C jsengines/v8
     mv jsengines/v8/v8-15.7.112.43-$V8_TARGET-static jsengines/v8/15.7.112.43-icu
   - Verify the files inside: run `shasum -a 256 -c SHA256SUMS` (macOS) or `sha256sum -c SHA256SUMS` (Linux) in jsengines/v8/15.7.112.43-icu.
   - Delete the downloaded tarball.

6. Build the release CLI:
   set -o pipefail
   $ZIG build crane-release -j2
   - Never run a bare `zig build`, and always pass `-j2`. Every artifact compiles the whole tree at about 6 GB of memory, and a bare build compiles about nineteen of them at once.
   - The first build takes about 15 to 45 minutes. Run it in the foreground or wait for it; do not start a second build while it runs.

7. Check the result:
   ./zig-out/bin/crane --version
   ./zig-out/bin/crane --dump-dom 'data:text/html,<body><script>document.body.textContent=6*7</script>'
   The last command must print exactly `<html><head></head><body>42</body></html>`: the page loaded and its script ran.

8. Report back: the Zig path, the V8 directory, the `crane --version` line and the `<html><head></head><body>42</body></html>` line. On a failure, report the command and its first error line, and do not try fixes beyond these steps; the build rules are in AGENTS.md and docs/building-v8.md.
```

## Getting V8

Crane links V8 15.7.112.43 (commit `307108153d1e`). [`building-v8.md`](building-v8.md) has the details: Chromium's `libc++`, ICU's data, Temporal's Rust, Chromium's Linux sysroot and the glibc floor, and the ELF `SHT_CREL` relocations Zig's linker needs stripped.

**A. Prebuilt archives** - the [`v8-prebuilt-15.7.112.43`](https://github.com/crane-casa/crane/releases/tag/v8-prebuilt-15.7.112.43) pre-release has `v8-15.7.112.43-<target>-<static|dynamic>.tar.gz` for the four targets:

```bash
tar -xzf v8-15.7.112.43-<target>-static.tar.gz -C ~/v8
(cd ~/v8/v8-15.7.112.43-<target>-static && sha256sum -c SHA256SUMS)     # macOS: shasum -a 256 -c
zig build crane-release -j2 -Dv8-dir=$HOME/v8/v8-15.7.112.43-<target>-static
```

Unpacked at `jsengines/v8/15.7.112.43-icu/`, `-Dv8-dir` can be left out.

**B. Statically, from source** (the default link, and the release builds'): a monolith - `libv8_monolith.a`, `libv8_libplatform_fat.a`, `libv8_libbase_fat.a`, `libc++_chromium.a`, `librust_v8.a` - with ICU's data linked in, so `crane` needs no `icudtl.dat` and no shared library. About 25 GB free while it builds; Xcode on macOS.

```bash
scripts/build-v8-15.7.sh all        # deps checkout build rust verify smoke install
scripts/build-v8-15.7.sh clean      # optional: ~10 GB of ninja intermediates
zig build crane-release -j2 -Dv8-link=static
```

On Linux both architectures compile against Chromium's Debian Bullseye sysroot (glibc 2.31), so a Crane linked with them for `-Dtarget=<arch>-linux-gnu.2.31` starts on every Linux with glibc 2.31 or newer.

**C. Dynamically, from source** - V8 as shared libraries (`libv8`, `libv8_libplatform`, `libv8_libbase`, Chromium's `libc++`, ICU's `libicuuc` and `libicui18n`), for faster relinks while developing. Installed beside a static install, in `out/dynamic/`:

```bash
scripts/build-v8-15.7.sh --dynamic all
zig build crane -j2 -Dv8-link=dynamic
./zig-out/bin/crane --version        # the libraries are found through the rpath the build records
```

A dynamically linked `crane` loads those libraries from the V8 directory it was built against (the build records it as the binary's rpath); move them with it, or set `DYLD_LIBRARY_PATH` (macOS) / `LD_LIBRARY_PATH` (Linux) to where they are.

## Build steps

```bash
zig build crane -j2                  # the CLI at -Doptimize (zig-out/bin/crane)
zig build crane-release -j2          # the release CLI: ReleaseSafe, debug information kept (and crane.dSYM on macOS)
zig build check-release-linkage -j2  # the release CLI loads only the system's libraries (with -Dtarget=<arch>-linux-gnu.2.31: and needs no newer glibc)
zig build crane-lib-release -j2      # libcrane.a + include/crane.h
zig build crane-webdriver -j2        # the WebDriver browser (zig-out/bin/crane-webdriver)
zig build test -j2                   # unit and integration tests, codegen-check, every boundary lint
zig build wpt-runner -j2             # the production WPT runner (the same build as crane-release)
```

## Running the Web Platform Tests

WPT is the submodule `tests/wpt` ([crane-casa/wpt](https://github.com/crane-casa/wpt)); its upstream files are never edited, and Crane's own testharness tests are in `tests/wpt/crane/`.

```bash
git submodule update --init tests/wpt
zig build wpt -j2 -- dom/nodes/
./zig-out/bin/wpt_runner --from-file=tests/wpt_0_1_worklist.txt --wpt-root=tests/wpt --parallel=4 --output=wpt-results/my-run
```

WPT judges two builds of one tree: the **production** runner (`wpt_runner`, Crane as `crane-release` builds it), which alone gives the counts and timings, and the **bug-finding** runner (`wpt_runner_bug_finding`: a leak-checking allocator, poison-on-free, Debug checks, the C sanitizers), whose results never count and which must find no crash, leak or poisoned read. [`wpt.md`](wpt.md) has the rest.
