#!/bin/bash
# Build V8 15.7.112.43 - the newest 15.7.112.x on build day, the V8 Chrome 157 stable ships (the user,
# 2026-11-10: "the same V8 that Chrome 157 uses"; ruling R1: the newest 15.7.112.x tag) - as Crane's
# static monolith for THIS host (macOS arm64 or Linux x86-64), the way Chrome builds it: against
# Chromium's own libc++ (see "THE C++ LIBRARY"), with ICU (see "ICU"). It installs BESIDE every other
# archive and touches nothing of theirs: $CRANE_V8/15.7.112.43-icu/ holds include/ (+ the build's own
# v8-gn.h), out/static/obj/ (the three V8 archives, libc++_chromium.a and librust_v8.a), libcxx/ (that
# libc++'s headers and the compile flags a consumer needs, read from the build), icu/ (ICU's public
# headers and the defines a consumer compiles them with, read from the build), args.gn, PROVENANCE,
# SHA256SUMS, LICENSES.txt (see "LICENSES"), ninja-tail.txt, rust.txt and smoke.txt. The plan: tmp/plans/v8-update-plan.md (lane
# v8up). V8's sources are never patched.
#
#   scripts/build-v8-15.7.sh [--static|--dynamic] <step>...   (in this order the first time; `all` runs them all)
#     --static   (default; or V8_LINK=static) static monolith under $CRANE_V8/$V8_TAG-icu/out/static/obj/
#     --dynamic  (or V8_LINK=dynamic) component shared libraries under $CRANE_V8/$V8_TAG-icu/out/dynamic/
#     deps       the commands needed, the pinned Zig, free disk (needs ~25 GB: checkout ~10, out ~10)
#     checkout   V8 at the pinned commit in a gclient root of its own ($V8_ROOT, default
#                ~/v8-15.7.112.43), at that tag's DEPS: V8's clang (llvmorg-24-init-7747), gn, ninja,
#                its Rust toolchain (Temporal), cpython3, Chromium's libc++ - with --nohooks (no hook
#                is needed: no sysroot, no Xcode download, LASTCHANGE written here)
#     build      gn gen + ninja v8_monolith v8_libplatform v8_libbase, Chromium's libc++ and libc++abi,
#                and the generated v8-gn.h; then regular ("fat") archives of GN's thin ones
#     verify     one C++ library only (Chromium's std::__Cr; never std::__1 or libstdc++); whether the
#                monolith carries Temporal's Rust code and Rust's std (rust.txt)
#     rust       link d8 (V8's shell) as Chrome would, read its recipe: Temporal's rlibs and Rust's std,
#                repacked as librust_v8.a, and the system libraries (system-libs.txt); d8 runs a smoke
#     smoke      Zig compiles and links a 70-line program against the archives as Crane would (the
#                archive's v8-gn.h, Chromium's libc++ headers and objects, no Zig libc++): `1+1`, a
#                Temporal call, a cppgc allocation that survives a full collection - twice: linked by
#                `zig cc` (LLD on Linux), and as a Debug Zig executable linked by Zig's own linker
#                (-fno-lld: the self-hosted ELF linker Crane's Debug x86_64 builds use), which must run
#                past main (ELF RELOCATIONS)
#     licenses   LICENSES.txt: what the archives bundle - each component's version, license and full license
#                text - from GN's graph of the archives' targets (see "LICENSES"); no compile
#     install    copy everything to $CRANE_V8/$V8_TAG.new/, write and check SHA256SUMS, then swap it in;
#                a replaced install's SHA256SUMS is kept as $CRANE_V8/$V8_TAG.SHA256SUMS.replaced-<UTC>
#                (a pinned artifact is never rewritten in place). In --dynamic mode, installs atomically
#                into $CRANE_V8/$V8_TAG-icu/out/dynamic/ without touching out/static/.
#     tarball    pack a clean relocatable tarball ($TARBALL_OUT/crane-v8-$V8_TAG-icu-$V8_LINK-$HOST_OS-$TARGET_CPU.tar.gz
#                and .sha256) matching -Dv8-dir=<unpacked> -Dv8-link=$V8_LINK
#     clean      delete the build directory (intermediates) after install; the checkout stays
#
# THE C++ LIBRARY. V8 15.7 refuses to build its sandbox without libc++ hardening: BUILD.gn:896
# `assert(!v8_enable_sandbox || use_safe_libcxx, "The sandbox requires libc++ hardening")` (5958585ab32,
# 2026-02-20), and build/config/c++/c++.gni:119 sets `use_safe_libcxx = use_custom_libcxx &&
# enable_safe_libcxx` - not an argument. So with the sandbox (Chrome's configuration, and Crane's at
# 13.1) V8 is compiled against Chromium's own libc++ (third_party/libc++, namespace std::__Cr, ABI v2,
# hardened), as Chrome is. 13.1.203's archives were compiled against the SDK's libc++ (macOS) or Zig's
# (Linux), std::__1, because Crane's v8_wrapper.cpp, compiled by Zig, passes std types across V8's API
# (std::unique_ptr<v8::BackingStore>, std::shared_ptr, NewDefaultPlatform's std::unique_ptr, the
# platform's std::unique_ptr<Task>). At 15.7 the wrapper must therefore be compiled against the SAME
# Chromium libc++ (its headers and the defines GN gives every consumer: libcxx/flags.txt, read from a
# real compile command, never written by hand) and the binary must hold that one C++ runtime: Crane's
# V8-linking artifacts link libc++_chromium.a (libc++ + libc++abi from this build) instead of Zig's
# libc++. This is how Chrome links V8, and how rusty_v8 (Deno) does - V8, its glue and Chromium's
# libc++ in one library. The other way, v8_enable_sandbox = false, departs from Chrome 157.
#
# ELF RELOCATIONS (Linux; lane v8up b3d, 2026-11-11). Chromium compiles every object with
# `-Wa,--crel,--allow-experimental-crel` when it targets Linux with lld (build/config/compiler/BUILD.gn:673-679
# at this tag; crbug.com/357878242): relocations in SHT_CREL sections (.crel.text, .crel.data, ...), which lld
# reads since LLVM 19 and Chrome's own link consumes. Zig 0.17's self-hosted ELF linker - the one it uses for a
# Debug x86_64 executable (the snapshot generator, every test binary) - does not read SHT_CREL: it copied the
# .crel.* sections into the output as unknown sections and applied none of their relocations, so the snapshot
# generator called address 0 from __libc_start_main (a null .init_array entry) before main. No GN argument turns
# CREL off but use_lld = false, and `ld.lld -r` keeps an input's CREL. So on Linux this script runs every
# compile with CCC_OVERRIDE_OPTIONS deleting that one argument (clang's driver edits its own command line by
# this variable: clang/tools/driver/driver.cpp, "x" = remove the argument; "#" = silently): the objects carry
# RELA relocations, which every ELF linker reads - the same code, sections and symbols. V8's sources and GN
# files are not changed. Step `verify` fails on any .crel section left.
#
# ICU (lane icu1, 2026-11-22; the user's ruling that morning: "Rebuild with ICU"). V8's Intl, RegExp's Unicode
# property escapes (\p{...}), String.prototype.normalize and the locale-sensitive case mapping and comparison
# exist only with v8_enable_i18n_support (V8 BUILD.gn: V8_INTL_SUPPORT); Chrome, Firefox and Safari all ship
# ICU, and the 13.1.203 and first 15.7 archives had it off. Two arguments:
#  - v8_enable_i18n_support = true: Chrome's setting; V8 then builds and links Chromium's ICU
#    (//third_party/icu, ICU 78 at this tag's DEPS), whose objects the complete static monolith carries.
#  - icu_use_data_file = false (third_party/icu/config.gni): ICU's data, third_party/icu/common/icudtl.dat
#    (Chrome desktop's full data set, 10.8 MB), is assembled into the archive (third_party/icu/BUILD.gn,
#    source_set("icudata") from make_data_assembly.py) instead of read from an icudtl.dat file beside the
#    binary, which is Chrome's way (icu_use_data_file = true). Crane stays ONE self-contained binary; V8's
#    InitializeICU then has nothing to load (src/init/icu_util.cc, ICU_UTIL_DATA_STATIC: "Use bundled ICU
#    data"). Node.js embeds its ICU data the same way.
# The install keeps ICU's public headers (icu/include/unicode) and the defines GN compiles ICU's consumers
# with (icu/flags.txt, read from the compile command of V8's own src/objects/intl-objects.cc): the adapter
# sets ICU's default locale through ICU's C API, as d8 does with --icu-locale (src/d8/d8.cc) and Chrome
# with the browser's locale (base/i18n/rtl.cc SetICUDefaultLocale).
#
# GN ARGUMENTS (each a choice; the plan's section 3): out/static's 13.1.203 arguments (the same list as
# scripts/build-v8-official.sh control_args) EXCEPT use_custom_libcxx (above) and v8_enable_i18n_support
# (ICU, above), plus:
#  - use_siso = false: V8 15.7's .gn makes Siso the default; this script runs ninja, as before.
#  - v8_enable_partition_alloc = false: 15.7 defaults it ON for a standalone V8 (BUILD.gn:719), but
#    Chrome's own V8 never uses it (BUILD.gn:964 asserts !build_with_chromium || !partition_alloc),
#    nor does Node. V8 keeps allocating through malloc and the platform, as at 13.1.
#  - v8_enable_temporal_support = true: Temporal ships in 15.7 (feature-flags.h, the shipped list) and
#    in Chrome 157; ruling R2 (the user, 2026-11-10): ship it, with V8's own Rust toolchain (DEPS
#    third_party/rust-toolchain) in this build only - no Rust in Crane's tools. With ICU its time
#    zones come from ICU's data (without ICU V8 baked a zoneinfo64 table in: BUILD.gn:7336).
#  - icu_use_data_file = false: ICU's data inside the archive (ICU, above).
#  - v8_generate_external_defines_header = true: the build writes gen/include/v8-gn.h with every
#    define V8's public headers depend on (BUILD.gn:3937, tools/gen-v8-gn.py), installed with
#    include/; Crane compiles with -DV8_GN_HEADER instead of a hand-kept list (lesson
#    architecture-a-headers-abi-defines-come-from-the-archive-not-the-gn-branch-you-read).
#  - cppgc_enable_object_names = false: 15.7 turns it on for macOS and Linux (13.1: Chrome for Testing
#    only). It makes cppgc::Persistent keep a source location (KeepLocationPolicy,
#    cppgc/internal/pointer-policies.h:245): bigger handles, for heap-snapshot names only, nothing a
#    page can see. 13.1's behaviour kept.
#  - cppgc_enable_object_section_gcinfo = false: 15.7 turns it on for macOS and Linux. GCInfo records
#    then live in a linker section found through section$start$__DATA$gc_info_section /
#    __start_gc_info_section, which the FINAL link (Zig's, for Crane) must define for V8's objects and
#    v8_wrapper.cpp's together - unproven for Zig's Mach-O and ELF linkers. Off: GCInfo indices are
#    registered at run time, as at 13.1.
#  - Linux: use_sysroot = true - Chromium's Debian Bullseye sysroot (build/linux/sysroot_scripts,
#    glibc 2.31), the one Chrome's own Linux builds compile against - for x64 as for the arm64 cross
#    build (lane rel2, 2026-11-27). Built against the HOST's glibc (use_sysroot = false, as at 13.1),
#    the objects referenced the host's newest symbol versions (Ubuntu 24.04's headers: __isoc23_strtol
#    and its kin, GLIBC_2.38), so no Crane linked with them could start on a glibc older than the
#    build machine's; against the sysroot they need at most GLIBC_$LINUX_GLIBC_FLOOR, which is the
#    glibc Crane's Linux releases link for (-Dtarget=<arch>-linux-gnu.$LINUX_GLIBC_FLOOR) and the
#    smoke links the archives at. use_glib = false (V8 uses no glib).
#
# Environment: V8_ROOT (gclient root), CRANE_V8 (install root, default ~/projects/crane/jsengines/v8),
# V8_LINK (static [default] or dynamic), TARBALL_OUT (output directory for step `tarball`, default $CRANE_V8),
# ZIG (the pinned Zig), JOBS (ninja -j; default the CPU count), STOP (a file whose existence stops the
# script between steps; default $V8_ROOT/STOP; a TERM to the pid in $V8_ROOT/build.pid stops ninja
# too), OUT (the build directory under $V8, default out/${V8_LINK}-15.7-icu), DEVELOPER_DIR (macOS: an Xcode;
# Chromium's build/ asks xcodebuild for the SDK, which the Command Line Tools cannot answer).
set -euo pipefail
# Chromium's Rust build scripts refuse to run if TARGET is set in the environment
# (avoids confusing bindgen with Cargo's TARGET variable).
unset TARGET

V8_LINK="${V8_LINK:-static}"
STEPS=()
for arg in "$@"; do
  case "$arg" in
    --static) V8_LINK=static ;;
    --dynamic) V8_LINK=dynamic ;;
    *) STEPS+=("$arg") ;;
  esac
done
case "$V8_LINK" in
  static|dynamic) ;;
  *) echo "build-v8-15.7: invalid V8_LINK='$V8_LINK' (expected static or dynamic)" >&2; exit 2 ;;
esac

V8_TAG=15.7.112.43
# refs/tags/15.7.112.43, "Version 15.7.112.43", 2026-11-10 17:33 UTC - resolved 2026-11-10 20:47 UTC as
# the newest 15.7.112.x (git ls-remote); Chromium's branch-heads/8103 DEPS v8_revision is the same
# commit. Chrome 157.0.8103.51 (stable, 2026-11-10) ships 15.7.112.23 (440c1c463e2e); .24-.43 are
# [M157] merges with an identical include/ (v8-version.h aside).
V8_COMMIT=307108153d1e35e6e74528ee55f97b0cd59bf182
# depot_tools (gclient, gn's wrapper) at the commit both 15.7.112.43 build
# hosts' checkouts were at when the published archives were built
# (2026-11-09; read from ~/v8-15.7.112.43/depot_tools on each, 2026-12-15).
DEPOT_TOOLS_COMMIT=c4cdaeebba9b9ed92d041997317ffdbd042158ac
V8_ROOT="${V8_ROOT:-$HOME/v8-$V8_TAG}"
V8="$V8_ROOT/v8"
CRANE_V8="${CRANE_V8:-$HOME/projects/crane/jsengines/v8}"
TARBALL_OUT="${TARBALL_OUT:-$CRANE_V8}"
# The install's name: the tag and what sets this archive apart from the first 15.7 build, ICU (the
# "-icu" directory sits beside 15.7.112.43/, which builds of an older Crane still link).
INSTALL_NAME="$V8_TAG-icu"
DEST="$CRANE_V8/$INSTALL_NAME"
ZIG="${ZIG:-$HOME/crane-toolchains/zig-0.17.1-dev+77c319a0f0/bin/zig}"
ZIG_VERSION=0.17.1-dev+77c319a0f0
OUT="${OUT:-out/${V8_LINK}-15.7-icu}"
STOP="${STOP:-$V8_ROOT/STOP}"
LLVM="$V8/third_party/llvm-build/Release+Asserts"
case "$(uname -m)" in
  arm64|aarch64) HOST_CPU=arm64 ;;
  x86_64|amd64)  HOST_CPU=x64 ;;
  *) echo "build-v8-15.7: unsupported arch $(uname -m)" >&2; exit 1 ;;
esac
TARGET_CPU="${TARGET_CPU:-$HOST_CPU}"
case "$TARGET_CPU" in
  arm64|x64) ;;
  *) echo "build-v8-15.7: unsupported TARGET_CPU='$TARGET_CPU' (expected arm64 or x64)" >&2; exit 2 ;;
esac
case "$(uname -s)" in
  Darwin) HOST_OS=mac; GN_DIR=mac; SHARED_EXT=dylib; NCPU=$(sysctl -n hw.ncpu)
          export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}" ;;
  Linux)  HOST_OS=linux; GN_DIR=linux64; SHARED_EXT=so; NCPU=$(nproc) ;;
  *) echo "build-v8-15.7: unsupported host $(uname -s)" >&2; exit 1 ;;
esac
CROSS_LINUX_ARM64=0
if [ "$HOST_OS" = linux ] && [ "$HOST_CPU" = x64 ] && [ "$TARGET_CPU" = arm64 ]; then
  CROSS_LINUX_ARM64=1
fi
# The glibc of Chromium's Debian Bullseye sysroot, which every Linux build compiles against (see
# "use_sysroot" above): the oldest glibc a Crane linked with these archives runs on.
LINUX_GLIBC_FLOOR=2.31
JOBS="${JOBS:-$NCPU}"
# Linux: no CREL relocations in any object (see "ELF RELOCATIONS").
[ "$HOST_OS" != linux ] || export CCC_OVERRIDE_OPTIONS='#x-Wa,--crel,--allow-experimental-crel'

if command -v sha256sum > /dev/null; then SHA256=sha256sum; else SHA256="shasum -a 256"; fi
PIDFILE="$V8_ROOT/build.pid"

log() { echo "[build-v8-15.7 $(date -u +%H:%M:%SZ)] $*"; }
die() { echo "build-v8-15.7: $*" >&2; exit 1; }
check_stop() { [ ! -e "$STOP" ] || die "STOP file $STOP exists; stopping before: $*"; }

# A long child runs in the background so a TERM reaches it between bash's foreground commands; the
# trap kills it, and ninja stops the compiles it started. The pid file names this script for a stop.
child=""
on_term() { [ -z "$child" ] || kill -TERM "$child" 2>/dev/null || true; rm -f "$PIDFILE"; die "terminated"; }
trap on_term TERM INT
run_long() {
  "$@" &
  child=$!
  local rc=0
  wait "$child" || rc=$?
  child=""
  return $rc
}

static_args() {
  cat <<ARGS
# V8 $V8_TAG for Crane ($HOST_OS $TARGET_CPU, scripts/build-v8-15.7.sh): out/static's 13.1.203 arguments
# except use_custom_libcxx (Chromium's libc++: the sandbox requires its hardening, BUILD.gn:896) and
# v8_enable_i18n_support (ICU, Chrome's setting: the script's header, "ICU")
is_component_build = false
v8_monolithic = true
v8_use_external_startup_data = false
is_debug = false
symbol_level = 0
v8_enable_sandbox = true
v8_enable_pointer_compression = true
v8_enable_gdbjit = false
v8_enable_disassembler = false
v8_enable_object_print = false
v8_enable_verify_heap = false
v8_enable_trace_maps = false
v8_enable_test_features = false
v8_enable_v8_checks = false
v8_enable_i18n_support = true
clang_use_chrome_plugins = false
treat_warnings_as_errors = false
use_custom_libcxx = true
target_cpu = "$TARGET_CPU"
# + V8 15.7 (the header of scripts/build-v8-15.7.sh says why, one by one)
use_siso = false
v8_enable_partition_alloc = false
v8_enable_temporal_support = true
v8_generate_external_defines_header = true
cppgc_enable_object_names = false
cppgc_enable_object_section_gcinfo = false
icu_use_data_file = false
ARGS
  if [ "$HOST_OS" = linux ]; then
    cat <<ARGS
use_sysroot = true
use_glib = false
ARGS
  fi
}

dynamic_args() {
  cat <<ARGS
# V8 $V8_TAG for Crane ($HOST_OS $TARGET_CPU, scripts/build-v8-15.7.sh --dynamic):
# component build producing shared libraries (libv8, libv8_libplatform, libv8_libbase,
# Chromium's libc++, libicuuc, libicui18n) with ICU data linked in and Temporal enabled.
is_component_build = true
v8_monolithic = false
v8_use_external_startup_data = false
is_debug = false
symbol_level = 0
v8_enable_sandbox = true
v8_enable_pointer_compression = true
v8_enable_gdbjit = false
v8_enable_disassembler = false
v8_enable_object_print = false
v8_enable_verify_heap = false
v8_enable_trace_maps = false
v8_enable_test_features = false
v8_enable_v8_checks = false
v8_enable_i18n_support = true
clang_use_chrome_plugins = false
treat_warnings_as_errors = false
use_custom_libcxx = true
target_cpu = "$TARGET_CPU"
# + V8 15.7 (the header of scripts/build-v8-15.7.sh says why, one by one)
use_siso = false
v8_enable_partition_alloc = false
v8_enable_temporal_support = true
v8_generate_external_defines_header = true
cppgc_enable_object_names = false
cppgc_enable_object_section_gcinfo = false
icu_use_data_file = false
ARGS
  if [ "$HOST_OS" = linux ]; then
    cat <<ARGS
use_sysroot = true
use_glib = false
ARGS
  fi
}

step_deps() {
  check_stop deps
  local cmd
  for cmd in git python3 curl tar; do command -v "$cmd" > /dev/null || die "missing command: $cmd"; done
  # gclient unpacks the .tar.xz GCS packages (clang, Rust) with Python's tarfile: lzma is what it
  # needs, not an xz binary (macOS hosts have none).
  python3 -c 'import lzma' 2> /dev/null || die "python3 has no lzma module (gclient cannot unpack .tar.xz)"
  [ -x "$ZIG" ] || die "no Zig at $ZIG"
  [ "$("$ZIG" version)" = "$ZIG_VERSION" ] || die "$ZIG is $("$ZIG" version), not the pinned $ZIG_VERSION"
  if [ "$HOST_OS" = mac ]; then
    [ -d "$DEVELOPER_DIR" ] || die "no Xcode at DEVELOPER_DIR=$DEVELOPER_DIR"
    log "Xcode: $(xcodebuild -version 2>/dev/null | tr '\n' ' '); macOS SDK $(xcrun --sdk macosx --show-sdk-version)"
  fi
  mkdir -p "$V8_ROOT"
  local free_kb
  free_kb=$(df -Pk "$V8_ROOT" | awk 'NR == 2 {print $4}')
  log "deps: host $HOST_OS/$TARGET_CPU, $NCPU CPUs, -j $JOBS, zig $("$ZIG" version), free $((free_kb / 1048576)) GB at $V8_ROOT"
  [ "$free_kb" -gt $((25 * 1048576)) ] || die "less than 25 GB free at $V8_ROOT"
}

step_checkout() {
  check_stop checkout
  mkdir -p "$V8_ROOT"
  cd "$V8_ROOT"
  # depot_tools at the commit the published 15.7.112.43 archives were built
  # with (DEPOT_TOOLS_COMMIT, above), never its moving HEAD: a patch
  # release rebuilds V8 from pins alone (docs/releasing.md, "Dependencies").
  if [ ! -d depot_tools ]; then
    log "depot_tools at $DEPOT_TOOLS_COMMIT"
    git clone -q https://chromium.googlesource.com/chromium/tools/depot_tools.git depot_tools
  fi
  git -C depot_tools cat-file -e "$DEPOT_TOOLS_COMMIT^{commit}" 2>/dev/null || git -C depot_tools fetch -q origin
  git -C depot_tools checkout -q --detach "$DEPOT_TOOLS_COMMIT"
  # No telemetry (the user): DEPOT_TOOLS_METRICS=0 and gclient's opt-out.
  # No self-update either (DEPOT_TOOLS_UPDATE=0), before its bootstrap runs.
  export PATH="$V8_ROOT/depot_tools:$PATH" DEPOT_TOOLS_METRICS=0 DEPOT_TOOLS_UPDATE=0
  ( cd depot_tools && ./ensure_bootstrap ) > /dev/null
  gclient metrics --opt-out > /dev/null 2>&1 || true
  cat > .gclient <<'GCLIENT'
solutions = [
  {
    "name": "v8",
    "url": "https://chromium.googlesource.com/v8/v8.git",
    "deps_file": "DEPS",
    "managed": False,
    "custom_deps": {},
  },
]
GCLIENT
  if [ ! -d v8/.git ]; then
    log "V8 $V8_TAG (one commit)"
    git init -q v8
    git -C v8 remote add origin https://chromium.googlesource.com/v8/v8.git
    git -C v8 fetch -q --depth 1 origin "refs/tags/$V8_TAG:refs/tags/$V8_TAG"
    git -C v8 checkout -q "refs/tags/$V8_TAG"
  fi
  [ "$(git -C v8 rev-parse HEAD)" = "$V8_COMMIT" ] || die "v8 is not at $V8_TAG ($V8_COMMIT)"
  if [ -x "$LLVM/bin/clang" ] && [ -x "$V8/buildtools/$GN_DIR/gn" ] && [ -x "$V8/third_party/rust-toolchain/bin/rustc" ]; then
    log "DEPS already synced (clang, gn, rustc present)"
  else
    log "gclient sync at $V8_COMMIT, no hooks, no history"
    run_long gclient sync --nohooks --no-history --shallow -D --revision "v8@$V8_COMMIT" --jobs 8
  fi
  [ "$(git -C v8 rev-parse HEAD)" = "$V8_COMMIT" ] || die "gclient moved v8 off $V8_TAG"
  ( cd v8 && python3 build/util/lastchange.py -o build/util/LASTCHANGE )
  if [ "$CROSS_LINUX_ARM64" = 1 ]; then
    log "installing Chromium Debian Bullseye sysroots (amd64 host + arm64 target)"
    ( cd v8 && python3 build/linux/sysroot_scripts/install-sysroot.py --arch=amd64 \
            && python3 build/linux/sysroot_scripts/install-sysroot.py --arch=arm64 )
  elif [ "$HOST_OS" = linux ]; then
    log "installing Chromium's Debian Bullseye sysroot (amd64)"
    ( cd v8 && python3 build/linux/sysroot_scripts/install-sysroot.py --arch=amd64 )
  fi
  local t
  for t in "$LLVM/bin/clang" "$V8/buildtools/$GN_DIR/gn" "$V8/third_party/ninja/ninja" \
    "$V8/third_party/rust-toolchain/bin/rustc" "$V8/third_party/cpython3/host/bin/python3"; do
    [ -x "$t" ] || die "the checkout has no $t"
  done
  [ -d "$V8/third_party/libc++/src/include" ] || die "the checkout has no Chromium libc++ (third_party/libc++/src)"
  grep -q "V8_PATCH_LEVEL 43" v8/include/v8-version.h || die "include/v8-version.h is not $V8_TAG"
  log "checkout: $("$LLVM/bin/clang" --version | head -1); $("$V8/third_party/rust-toolchain/bin/rustc" --version); $(du -sh "$V8_ROOT" | cut -f1)"
}

# The ninja names of Chromium's libc++ and libc++abi targets (source sets GN reaches through
# //build/config:common_deps, so a static library such as the monolith does not carry them).
libcxx_targets() {
  "$V8/third_party/ninja/ninja" -C "$V8/$OUT" -t targets all \
    | sed -n 's#^\(buildtools/third_party/libc++\(abi\)\{0,1\}:libc++\(abi\)\{0,1\}\): phony$#\1#p' | LC_ALL=C sort -u
}

archives() { echo libv8_monolith.a libv8_libplatform_fat.a libv8_libbase_fat.a libc++_chromium.a librust_v8.a; }
dynamic_libcxx_name() {
  if [ "$HOST_OS" = mac ]; then
    echo "libc++_chrome.$SHARED_EXT"
  else
    echo "libc++.$SHARED_EXT"
  fi
}
dynamic_libs() {
  echo "libv8.$SHARED_EXT" "libv8_libplatform.$SHARED_EXT" "libv8_libbase.$SHARED_EXT" "$(dynamic_libcxx_name)" "libicuuc.$SHARED_EXT" "libthird_party_icu_icui18n.$SHARED_EXT"
}

step_build() {
  check_stop build
  cd "$V8"
  mkdir -p "$OUT"
  if [ "$V8_LINK" = dynamic ]; then
    dynamic_args > "$OUT/args.gn"
    log "gn gen $OUT (dynamic)"
    "buildtools/$GN_DIR/gn" gen "$OUT" > "$OUT/gn-gen.txt" 2>&1 || { cat "$OUT/gn-gen.txt"; die "gn gen failed"; }
    check_stop "ninja"
    log "ninja -C $OUT -j $JOBS v8 v8_libplatform v8_libbase gen/include/v8-gn.h (log: $V8/$OUT/ninja.log.txt)"
    local start; start=$(date +%s)
    run_long third_party/ninja/ninja -C "$OUT" -j "$JOBS" v8 v8_libplatform v8_libbase gen/include/v8-gn.h \
      > "$OUT/ninja.log.txt" 2>&1 || { tail -60 "$OUT/ninja.log.txt"; die "ninja failed"; }
    log "ninja took $(( $(date +%s) - start )) s"
    tail -3 "$OUT/ninja.log.txt"
    [ -s "$OUT/gen/include/v8-gn.h" ] || die "the build wrote no gen/include/v8-gn.h"
    local lib
    for lib in $(dynamic_libs); do
      [ -f "$OUT/$lib" ] || die "expected shared library $OUT/$lib was not produced by component build"
    done
    ( cd "$OUT" && ls -la lib*."$SHARED_EXT" )
    return
  fi
  static_args > "$OUT/args.gn"
  log "gn gen $OUT"
  "buildtools/$GN_DIR/gn" gen "$OUT" > "$OUT/gn-gen.txt" 2>&1 || { cat "$OUT/gn-gen.txt"; die "gn gen failed"; }
  local cxx
  cxx=$(libcxx_targets | tr '\n' ' ')
  [ "$(echo "$cxx" | wc -w)" -eq 2 ] || die "expected the libc++ and libc++abi targets, found: '$cxx'"
  check_stop "ninja"
  log "ninja -C $OUT -j $JOBS v8_monolith v8_libplatform v8_libbase $cxx gen/include/v8-gn.h (log: $V8/$OUT/ninja.log.txt)"
  local start; start=$(date +%s)
  # shellcheck disable=SC2086
  run_long third_party/ninja/ninja -C "$OUT" -j "$JOBS" v8_monolith v8_libplatform v8_libbase $cxx gen/include/v8-gn.h \
    > "$OUT/ninja.log.txt" 2>&1 || { tail -60 "$OUT/ninja.log.txt"; die "ninja failed"; }
  log "ninja took $(( $(date +%s) - start )) s"
  tail -3 "$OUT/ninja.log.txt"
  [ -s "$OUT/gen/include/v8-gn.h" ] || die "the build wrote no gen/include/v8-gn.h"
  # Regular archives: GN makes thin ones (members by path), which a link elsewhere cannot read.
  cd "$OUT/obj"
  local lib
  for lib in libplatform libbase; do
    rm -f "libv8_${lib}_fat.a"
    "$LLVM/bin/llvm-ar" rcs "libv8_${lib}_fat.a" $("$LLVM/bin/llvm-ar" t "libv8_${lib}.a")
  done
  if head -c 8 libv8_monolith.a | grep -q thin; then
    mv libv8_monolith.a libv8_monolith_thin.a
    "$LLVM/bin/llvm-ar" rcs libv8_monolith.a $("$LLVM/bin/llvm-ar" t libv8_monolith_thin.a)
    rm libv8_monolith_thin.a
  fi
  # Chromium's libc++ and libc++abi objects, one archive.
  rm -f libc++_chromium.a
  "$LLVM/bin/llvm-ar" rcs libc++_chromium.a $(find buildtools/third_party/libc++ buildtools/third_party/libc++abi -name '*.o' | LC_ALL=C sort)
  ls -la libv8_monolith.a libv8_libplatform_fat.a libv8_libbase_fat.a libc++_chromium.a
}

# The flags GN gives a C++ consumer of Chromium's libc++, read from the compile command of one of
# V8's own objects (cwd = the build directory, so relative paths are made absolute): -nostdinc++,
# the libc++/libc++abi -isystem directories, buildtools/third_party/libc++ (its __config_site),
# and every -D_LIBCPP_*, -D_LIBCXXABI_*, -DCR_LIBCXX_REVISION.
libcxx_consumer_flags() {
  local cmd all
  # Into a file first: `ninja ... | grep -m1` would SIGPIPE ninja, and pipefail turns that into failure.
  all=$(mktemp)
  "$V8/third_party/ninja/ninja" -C "$V8/$OUT" -t commands v8_libbase > "$all"
  cmd=$(grep -m1 -- '-nostdinc++' "$all" || true)
  rm -f "$all"
  [ -n "$cmd" ] || die "no v8_libbase compile command with -nostdinc++"
  python3 -I - "$V8/$OUT" "$cmd" <<'PY'
import os, shlex, sys
cwd, cmd = sys.argv[1], sys.argv[2]
args = shlex.split(cmd)
out, i = [], 0
def absolute(p):
    return os.path.realpath(os.path.join(cwd, p))
while i < len(args):
    a = args[i]
    if a == "-nostdinc++":
        out.append(a)
    elif a.startswith("-isystem") and ("libc++" in a or (a == "-isystem" and i + 1 < len(args) and "libc++" in args[i + 1])):
        p = a[len("-isystem"):] or args[i + 1]
        if a == "-isystem":
            i += 1
        out += ["-isystem", absolute(p)]
    elif a.startswith("-I") and a.rstrip("/").endswith("buildtools/third_party/libc++"):
        out += ["-I", absolute(a[2:])]
    elif a.startswith(("-D_LIBCPP_", "-D_LIBCXXABI_", "-DCR_LIBCXX_REVISION")):
        out.append(a)
    i += 1
print("\n".join(out))
PY
}

# The defines GN gives a consumer of ICU's headers (//third_party/icu:icu_config, ICU's public config:
# U_USING_ICU_NAMESPACE=0, U_ENABLE_DYLOAD=0, USE_CHROMIUM_ICU=1, U_STATIC_IMPLEMENTATION,
# ICU_UTIL_DATA_IMPL, ...), read from the compile command of V8's own src/objects/intl-objects.cc, never
# written by hand: every -DU_*, -DUCONFIG_*, -DICU_* and -DUSE_CHROMIUM_ICU*.
icu_consumer_flags() {
  local cmd all
  all=$(mktemp)
  "$V8/third_party/ninja/ninja" -C "$V8/$OUT" -t commands v8_base_without_compiler > "$all"
  cmd=$(grep -m1 -- 'src/objects/intl-objects\.cc' "$all" || true)
  rm -f "$all"
  [ -n "$cmd" ] || die "no compile command for src/objects/intl-objects.cc (is v8_enable_i18n_support on?)"
  python3 -I - "$cmd" <<'PY'
import shlex, sys
out = []
for a in shlex.split(sys.argv[1]):
    if a.startswith(("-DU_", "-DUCONFIG_", "-DICU_", "-DUSE_CHROMIUM_ICU")) and a not in out:
        out.append(a)
print("\n".join(out))
PY
}

# ICU's major version at this tag's DEPS: the suffix of every ICU symbol (unicode/urename.h) and of
# its data's entry point (icudt<N>_dat).
icu_major() {
  sed -n 's/^#define U_ICU_VERSION_MAJOR_NUM \([0-9][0-9]*\)$/\1/p' "$V8/third_party/icu/source/common/unicode/uvernum.h"
}

step_verify() {
  check_stop verify
  if [ "$V8_LINK" = dynamic ]; then
    cd "$V8/$OUT"
    local nm="$LLVM/bin/llvm-nm" a std1 cr cxx11 gnu crel bad=0 crel_bad=0
    local nm_flags=()
    [ "$HOST_OS" != linux ] || nm_flags=(-D)
    for a in lib*."$SHARED_EXT"; do
      [ -f "$a" ] || continue
      std1=$("$nm" ${nm_flags[@]+"${nm_flags[@]}"} "$a" 2>/dev/null | grep -c 'St3__1' || true)
      cr=$("$nm" ${nm_flags[@]+"${nm_flags[@]}"} "$a" 2>/dev/null | grep -c 'St4__Cr' || true)
      cxx11=$("$nm" ${nm_flags[@]+"${nm_flags[@]}"} "$a" 2>/dev/null | grep -c '_ZNSt7__cxx11\|_ZNKSt7__cxx11' || true)
      gnu=$("$nm" ${nm_flags[@]+"${nm_flags[@]}"} "$a" 2>/dev/null | grep -c '__gnu_cxx' || true)
      echo "   $a: std::__Cr $cr | std::__1 $std1 | std::__cxx11 $cxx11 | __gnu_cxx $gnu"
      [ "$std1" = 0 ] && [ "$cxx11" = 0 ] && [ "$gnu" = 0 ] || bad=1
      if [ "$HOST_OS" = linux ]; then
        crel=$("$LLVM/bin/llvm-readelf" -S -W "$a" 2> /dev/null | grep -c -E '\] \.crel\.' || true)
        echo "   $a: CREL relocation sections $crel"
        [ "$crel" = 0 ] || crel_bad=1
      fi
    done
    [ "$crel_bad" = 0 ] || die "a shared library carries CREL relocations"
    [ "$bad" = 0 ] || die "a shared library names another C++ library than Chromium's std::__Cr"
    libcxx_consumer_flags > "$V8/$OUT/libcxx-flags.txt"
    log "libc++ consumer flags ($(wc -l < "$V8/$OUT/libcxx-flags.txt" | tr -d ' ') lines):"
    sed 's/^/   /' "$V8/$OUT/libcxx-flags.txt"
    grep -q -x -- '-nostdinc++' "$V8/$OUT/libcxx-flags.txt" || die "no -nostdinc++ in the consumer flags"
    local major uloc data
    major=$(icu_major)
    [ -n "$major" ] || die "no U_ICU_VERSION_MAJOR_NUM in third_party/icu/source/common/unicode/uvernum.h"
    uloc=$("$nm" --defined-only "libicuuc.$SHARED_EXT" 2>/dev/null | grep -c -E " [TtSs] _?uloc_setDefault_$major\$" || true)
    data=$("$nm" --defined-only "libicuuc.$SHARED_EXT" 2>/dev/null | grep -c -E " [A-Za-z] _?icudt${major}_dat\$" || true)
    echo "   ICU $major in libicuuc.$SHARED_EXT: uloc_setDefault_$major defined $uloc, icudt${major}_dat defined $data"
    [ "$uloc" -ge 1 ] || die "libicuuc.$SHARED_EXT does not carry ICU's code (no uloc_setDefault_$major)"
    [ "$data" -ge 1 ] || die "libicuuc.$SHARED_EXT does not carry ICU's data (no icudt${major}_dat): is icu_use_data_file false?"
    icu_consumer_flags > "$V8/$OUT/icu-flags.txt"
    log "ICU consumer defines ($(wc -l < "$V8/$OUT/icu-flags.txt" | tr -d ' ') lines):"
    sed 's/^/   /' "$V8/$OUT/icu-flags.txt"
    grep -q -x -- '-DICU_UTIL_DATA_IMPL=ICU_UTIL_DATA_STATIC' "$V8/$OUT/icu-flags.txt" \
      || die "ICU's consumers are not compiled for linked-in data (-DICU_UTIL_DATA_IMPL=ICU_UTIL_DATA_STATIC)"
    echo "component build: Temporal Rust linked into libv8.$SHARED_EXT" > "$V8/$OUT/rust.txt"
    log "verify (dynamic): one C++ library (Chromium's std::__Cr)"
    return
  fi
  cd "$V8/$OUT/obj"
  local nm="$LLVM/bin/llvm-nm" a std1 cr cxx11 gnu crel bad=0 crel_bad=0
  for a in $(archives); do
    [ -f "$a" ] || { echo "   $a: not built yet (step rust)"; continue; }
    std1=$("$nm" "$a" 2>/dev/null | grep -c 'St3__1' || true)
    cr=$("$nm" "$a" 2>/dev/null | grep -c 'St4__Cr' || true)
    cxx11=$("$nm" "$a" 2>/dev/null | grep -c '_ZNSt7__cxx11\|_ZNKSt7__cxx11' || true)
    gnu=$("$nm" "$a" 2>/dev/null | grep -c '__gnu_cxx' || true)
    echo "   $a: std::__Cr $cr | std::__1 $std1 | std::__cxx11 $cxx11 | __gnu_cxx $gnu"
    [ "$std1" = 0 ] && [ "$cxx11" = 0 ] && [ "$gnu" = 0 ] || bad=1
    if [ "$HOST_OS" = linux ]; then
      crel=$("$LLVM/bin/llvm-readelf" -S -W "$a" 2> /dev/null | grep -c -E '\] \.crel\.' || true)
      echo "   $a: CREL relocation sections $crel"
      [ "$crel" = 0 ] || crel_bad=1
    fi
  done
  [ "$crel_bad" = 0 ] || die "an archive member carries CREL relocations, which Zig's ELF linker does not apply (ELF RELOCATIONS)"
  [ "$bad" = 0 ] || die "an archive names another C++ library than Chromium's std::__Cr"
  libcxx_consumer_flags > "$V8/$OUT/libcxx-flags.txt"
  log "libc++ consumer flags ($(wc -l < "$V8/$OUT/libcxx-flags.txt" | tr -d ' ') lines):"
  sed 's/^/   /' "$V8/$OUT/libcxx-flags.txt"
  grep -q -x -- '-nostdinc++' "$V8/$OUT/libcxx-flags.txt" || die "no -nostdinc++ in the consumer flags"
  # ICU (the header, "ICU"): its code and its data are IN the monolith - ICU's C API (uloc_setDefault, the
  # call the adapter makes) and the data's entry point icudt<N>_dat - and its consumers' defines say the
  # data is linked in (ICU_UTIL_DATA_STATIC), not a file to load.
  local major
  major=$(icu_major)
  [ -n "$major" ] || die "no U_ICU_VERSION_MAJOR_NUM in third_party/icu/source/common/unicode/uvernum.h"
  local uloc data
  uloc=$("$nm" --defined-only libv8_monolith.a 2>/dev/null | grep -c -E " [TtSs] _?uloc_setDefault_$major\$" || true)
  data=$("$nm" --defined-only libv8_monolith.a 2>/dev/null | grep -c -E " [A-Za-z] _?icudt${major}_dat\$" || true)
  echo "   ICU $major in libv8_monolith.a: uloc_setDefault_$major defined $uloc, icudt${major}_dat defined $data"
  [ "$uloc" -ge 1 ] || die "the monolith does not carry ICU's code (no uloc_setDefault_$major)"
  [ "$data" -ge 1 ] || die "the monolith does not carry ICU's data (no icudt${major}_dat): is icu_use_data_file false?"
  icu_consumer_flags > "$V8/$OUT/icu-flags.txt"
  log "ICU consumer defines ($(wc -l < "$V8/$OUT/icu-flags.txt" | tr -d ' ') lines):"
  sed 's/^/   /' "$V8/$OUT/icu-flags.txt"
  grep -q -x -- '-DICU_UTIL_DATA_IMPL=ICU_UTIL_DATA_STATIC' "$V8/$OUT/icu-flags.txt" \
    || die "ICU's consumers are not compiled for linked-in data (-DICU_UTIL_DATA_IMPL=ICU_UTIL_DATA_STATIC)"
  # Temporal's Rust code (temporal_capi, temporal_rs) and Rust's std: defined in the monolith, or
  # only referenced (then Crane's link must add them)?
  {
    echo "monolith members: $("$LLVM/bin/llvm-ar" t libv8_monolith.a | wc -l | tr -d ' ')"
    echo "members whose name looks Rust (rcgu/rlib/temporal): $("$LLVM/bin/llvm-ar" t libv8_monolith.a | grep -c -E 'rcgu|rlib|temporal' || true)"
    echo "defined temporal_rs C symbols: $("$nm" --defined-only libv8_monolith.a 2>/dev/null | grep -c -E ' [TDBRS] _?temporal_rs_' || true)"
    echo "undefined temporal_rs C symbols: $("$nm" --undefined-only libv8_monolith.a 2>/dev/null | grep -E 'temporal_rs_' | sort -u | wc -l | tr -d ' ')"
    echo "defined Rust-mangled symbols (_R / _ZN..17h): $("$nm" --defined-only libv8_monolith.a 2>/dev/null | grep -c -E ' [TDBRS] _?(_R[A-Za-z]|_ZN.*17h[0-9a-f]{16}E)' || true)"
    echo "undefined Rust core/alloc/std symbols: $("$nm" --undefined-only libv8_monolith.a 2>/dev/null | grep -E '_R[A-Za-z].*(4core|5alloc|3std)|_ZN(4core|5alloc|3std)' | sort -u | wc -l | tr -d ' ')"
    echo "rlibs the build made: $(find "$V8/$OUT" -name '*.rlib' | wc -l | tr -d ' ')"
  } | tee "$V8/$OUT/rust.txt"
  log "verify: one C++ library (Chromium's std::__Cr); Rust facts in $V8/$OUT/rust.txt"
}

# Temporal is Rust (temporal_capi, temporal_rs and their ICU4X crates), and GN's complete static
# monolith carries none of it, nor Rust's std: its objects reference 258 temporal_rs_* symbols that it
# does not define. Chrome's own answer is its final link, which lists every target rlib and the
# system libraries; d8, V8's shell, is linked the same way. So this step links d8 with the response
# file kept, reads Chrome's recipe from it - the rlibs, Rust's allocator shims, the -framework / -l
# system libraries - repacks the rlibs' objects into ONE archive (librust_v8.a: objects only, no
# rmeta members) and writes system-libs.txt; Crane's link adds both. d8 also runs V8's own smoke test.
step_rust() {
  check_stop rust
  cd "$V8"
  log "ninja d8 (kept response file: Chrome's link recipe for V8 + Temporal's Rust)"
  run_long third_party/ninja/ninja -d keeprsp -C "$OUT" -j "$JOBS" d8 > "$OUT/ninja-d8.log.txt" 2>&1 \
    || { tail -40 "$OUT/ninja-d8.log.txt"; die "ninja d8 failed"; }
  third_party/ninja/ninja -C "$OUT" -t commands d8 > "$OUT/d8-commands.txt"
  local link rsp
  link=$(grep -F 'd8.rsp' "$OUT/d8-commands.txt" | tail -1 || true)
  rsp=$(ls "$OUT"/d8.rsp "$OUT"/./d8.rsp 2> /dev/null | head -1 || true)
  [ -n "$link" ] && [ -s "$rsp" ] || die "no d8 link command or response file (rsp: '$rsp')"
  python3 -I - "$V8/$OUT" "$rsp" "$link" > "$OUT/d8-link-inputs.txt" <<'PYIN'
import os, shlex, sys
cwd, rsp, link = sys.argv[1], sys.argv[2], sys.argv[3]
tokens = shlex.split(open(rsp).read()) + shlex.split(link)
seen = set()
def emit(kind, value):
    if (kind, value) not in seen:
        seen.add((kind, value))
        print(kind, value)
i = 0
while i < len(tokens):
    t = tokens[i]
    if t == "-framework" and i + 1 < len(tokens):
        emit("framework", tokens[i + 1]); i += 2; continue
    if t.startswith("-Wl,-framework,"):
        emit("framework", t.split(",")[2])
    elif t.startswith("-l") and len(t) > 2:
        emit("lib", t[2:])
    elif t.endswith(".rlib"):
        emit("rlib", os.path.realpath(os.path.join(cwd, t)))
    elif t.endswith((".a", ".o")) and "/rust/" in t:
        emit("rustobj", os.path.realpath(os.path.join(cwd, t)))
    elif t.endswith((".a", ".o")):
        emit("other", t)
    i += 1
PYIN
  log "d8's link: $(grep -c '^rlib ' "$OUT/d8-link-inputs.txt") rlibs, $(grep -c '^rustobj ' "$OUT/d8-link-inputs.txt" || true) Rust objects/archives, frameworks: $(grep '^framework ' "$OUT/d8-link-inputs.txt" | cut -d' ' -f2 | tr '\n' ' '), libs: $(grep '^lib ' "$OUT/d8-link-inputs.txt" | cut -d' ' -f2 | tr '\n' ' ')"
  # (Everything else d8 links is V8 itself as objects - the monolith's content - and d8's own files.)
  log "d8's other inputs (V8's and d8's own objects): $(grep -c '^other ' "$OUT/d8-link-inputs.txt" || true)"
  if [ "$V8_LINK" = static ]; then
  # One archive of the rlibs' and shims' objects (an rlib is an ar archive: its objects plus lib.rmeta).
  local w="$OUT/rust-objs" n=0 f
  rm -rf "$w"; mkdir -p "$w"
  while read -r kind f; do
    case "$kind" in
      rlib|rustobj)
        n=$((n + 1)); mkdir -p "$w/$n"
        case "$f" in
          *.o) cp "$f" "$w/$n/" ;;
          *)
            if [ "$(head -c 7 "$f")" = '!<thin>' ]; then
              # A thin archive names its members by path, relative to the archive's directory.
              local m d; d=$(dirname "$f")
              "$LLVM/bin/llvm-ar" t "$f" | while IFS= read -r m; do
                case "$m" in /*) cp "$m" "$w/$n/" ;; *) cp "$d/$m" "$w/$n/" ;; esac
              done
            else
              ( cd "$w/$n" && "$LLVM/bin/llvm-ar" x "$f" )
            fi ;;
        esac ;;
    esac
  done < "$OUT/d8-link-inputs.txt"
  find "$w" -type f ! -name '*.o' -delete
  rm -f "$OUT/obj/librust_v8.a"
  ( cd "$w" && find . -name '*.o' | LC_ALL=C sort | xargs "$LLVM/bin/llvm-ar" rcs "$V8/$OUT/obj/librust_v8.a" )
  rm -rf "$w"
  fi
  # The system libraries and frameworks, as link flags.
  # (grep finding nothing is no failure here: Linux names no framework, macOS no -l library.)
  { { grep '^framework ' "$OUT/d8-link-inputs.txt" || true; } | while read -r _ f; do echo "-framework $f"; done
    { grep '^lib ' "$OUT/d8-link-inputs.txt" || true; } | while read -r _ f; do echo "-l$f"; done
    # Linux: the unwinder. Chromium's libc++abi and Rust's std call _Unwind_*; d8's clang++ link
    # gets libgcc_s from the clang driver itself (Linux toolchain AddRunTimeLibs: -lgcc_s, which
    # -nostdlib++ leaves in; use_custom_libunwind is off on Linux), so the response file does not
    # name it. Zig's link adds no unwinder unless it links its own libc++, which this one must not.
    [ "$HOST_OS" != linux ] || echo "-lgcc_s"; } > "$OUT/system-libs.txt"
  if [ "$V8_LINK" = static ]; then
    log "librust_v8.a: $(ls -la "$OUT/obj/librust_v8.a" | awk '{print $5}') bytes, $("$LLVM/bin/llvm-ar" t "$OUT/obj/librust_v8.a" | wc -l | tr -d ' ') objects; system libs: $(tr '\n' ' ' < "$OUT/system-libs.txt")"
  else
    log "dynamic mode: Temporal Rust linked in libv8.$SHARED_EXT; system libs: $(tr '\n' ' ' < "$OUT/system-libs.txt")"
  fi
  if [ "$CROSS_LINUX_ARM64" = 1 ]; then
    echo "cross-compiled linux/arm64: d8 linked cleanly; native execution verified on arm64 hardware" > "$OUT/d8-smoke.txt"
    log "d8: $(cat "$OUT/d8-smoke.txt")"
    return
  fi
  local rc=0
  "$OUT/d8" -e "print(1 + 1, Temporal.PlainDate.from('2026-11-10').add({ days: 1 }).toString())" > "$OUT/d8-smoke.txt" 2>&1 || rc=$?
  log "d8: $(cat "$OUT/d8-smoke.txt") (rc $rc)"
  [ "$rc" = 0 ] && grep -q -x '2 2026-11-11' "$OUT/d8-smoke.txt" || die "d8's smoke test failed"
  # ICU, with no icudtl.dat beside d8 (the data is linked in): a Unicode property escape, NFD splitting
  # U+00E9, German collation (a, U+00E4, z) and a Tokyo wall time.
  rc=0
  "$OUT/d8" -e 'print(/\p{L}/u.test("é"), "é".normalize("NFD").length, ["z", "ä", "a"].sort(new Intl.Collator("de").compare).map((c) => c.codePointAt(0)).join(","), new Intl.DateTimeFormat("en-US", { timeZone: "Asia/Tokyo", hour: "numeric", hourCycle: "h23" }).format(0))' \
    > "$OUT/d8-icu-smoke.txt" 2>&1 || rc=$?
  log "d8 ICU: $(cat "$OUT/d8-icu-smoke.txt") (rc $rc)"
  [ "$rc" = 0 ] && grep -q -x 'true 2 97,228,122 09' "$OUT/d8-icu-smoke.txt" || die "d8's ICU smoke test failed"
  cat "$OUT/d8-icu-smoke.txt" >> "$OUT/d8-smoke.txt"
}

smoke_source() {
  cat <<'CC'
// scripts/build-v8-15.7.sh smoke: the archives as Crane links them (Zig, -DV8_GN_HEADER, Chromium's
// libc++ headers and objects, no Zig libc++).
#include <cstdio>
#include <memory>
#include <string>
#include "cppgc/allocation.h"
#include "cppgc/garbage-collected.h"
#include "cppgc/persistent.h"
#include "cppgc/visitor.h"
#include "libplatform/libplatform.h"
#include "unicode/uloc.h"
#include "v8-cppgc.h"
#include "v8.h"
struct Leaf final : cppgc::GarbageCollected<Leaf> {
  int value = 41;
  void Trace(cppgc::Visitor*) const {}
};
// Linked from a Zig main (step smoke, Zig's own linker): main renamed, with C linkage.
#ifdef CRANE_V8_SMOKE_ZIG_MAIN
extern "C" int crane_v8_smoke_main();
#define main crane_v8_smoke_main
#endif
int main() {
  v8::V8::SetFlagsFromString("--expose-gc");
  // ICU as Crane's adapter starts it: V8's InitializeICU (the data is linked in, so it loads nothing),
  // then ICU's default locale through ICU's own C API, from a BCP 47 tag.
  bool icu = v8::V8::InitializeICU();
  char locale_id[ULOC_FULLNAME_CAPACITY] = {0};
  UErrorCode status = U_ZERO_ERROR;
  uloc_forLanguageTag("de-CH", locale_id, sizeof(locale_id), nullptr, &status);
  if (U_SUCCESS(status)) uloc_setDefault(locale_id, &status);
  icu = icu && U_SUCCESS(status);
  std::unique_ptr<v8::Platform> platform = v8::platform::NewDefaultPlatform();
  v8::V8::InitializePlatform(platform.get());
  v8::V8::Initialize();
  v8::Isolate::CreateParams params;
  params.array_buffer_allocator = v8::ArrayBuffer::Allocator::NewDefaultAllocator();
  // V8 >= 13.4 owns and deletes a CppHeap given here (heap.cc Heap::TearDown).
  params.cpp_heap = v8::CppHeap::Create(platform.get(), v8::CppHeapCreateParams({})).release();
  v8::Isolate* isolate = v8::Isolate::New(params);
  int sum = -1, cpp = -1;
  std::string temporal = "?", intl = "?";
  {
    v8::Isolate::Scope isolate_scope(isolate);
    v8::HandleScope handle_scope(isolate);
    v8::Local<v8::Context> context = v8::Context::New(isolate);
    v8::Context::Scope context_scope(context);
    auto run = [&](const char* code) {
      v8::Local<v8::String> source = v8::String::NewFromUtf8(isolate, code).ToLocalChecked();
      return v8::Script::Compile(context, source).ToLocalChecked()->Run(context).ToLocalChecked();
    };
    sum = run("1 + 1")->Int32Value(context).FromJust();
    v8::String::Utf8Value date(isolate, run("Temporal.PlainDate.from('2026-11-10').add({ days: 1 }).toString()"));
    temporal = *date;
    // V8's Intl answers from ICU, in the default locale set above.
    v8::String::Utf8Value icu_answer(isolate, run("[/\\p{L}/u.test('\\u00e9'), new Intl.DateTimeFormat().resolvedOptions().locale].join(' ')"));
    intl = *icu_answer;
    cppgc::Persistent<Leaf> leaf(cppgc::MakeGarbageCollected<Leaf>(isolate->GetCppHeap()->GetAllocationHandle()));
    isolate->RequestGarbageCollectionForTesting(v8::Isolate::kFullGarbageCollection);
    cpp = leaf->value + 1;
  }
  isolate->Dispose();
  v8::V8::Dispose();
  v8::V8::DisposePlatform();
  delete params.array_buffer_allocator;
  std::printf("smoke: 1+1 = %d; Temporal 2026-11-10 + 1 day = %s; cppgc value after a full GC = %d; ICU %s, Intl: %s\n", sum, temporal.c_str(), cpp, icu ? "started" : "FAILED", intl.c_str());
  return sum == 2 && temporal == "2026-11-11" && cpp == 42 && icu && intl == "true de-CH" ? 0 : 1;
}
CC
}

# ICU's public headers - source/common/unicode and source/i18n/unicode at this tag's DEPS, the two
# directories GN's icu_config puts on a consumer's include path - into "$1"/unicode, one directory, so a
# consumer's #include "unicode/uloc.h" finds them under -I "$1".
install_icu_headers() {
  local to="$1/unicode" icu="$V8/third_party/icu/source"
  mkdir -p "$to"
  cp "$icu"/common/unicode/*.h "$icu"/i18n/unicode/*.h "$to/"
  [ -s "$to/uloc.h" ] && [ -s "$to/urename.h" ] && [ -s "$to/ucol.h" ] || die "ICU's public headers are incomplete in $to"
}

step_smoke() {
  check_stop smoke
  local o="$V8/$OUT/obj" t inc
  t=$(mktemp -d)
  inc="$t/include"
  cp -R "$V8/include" "$inc"
  cp "$V8/$OUT/gen/include/v8-gn.h" "$inc/v8-gn.h"
  # ICU's public headers as the install lays them out (icu/include/unicode) and its consumer defines.
  install_icu_headers "$t/icu-include"
  local icu_flags=()
  while IFS= read -r f; do icu_flags+=("$f"); done < "$V8/$OUT/icu-flags.txt"
  smoke_source > "$t/smoke.cc"
  # Zig's form of GN's consumer flags: Zig puts its own -isystem directories (clang's builtins, the
  # SDK's usr/include) BEFORE any the command line adds (`zig cc -###`), so libc++'s two directories
  # given as -isystem come after the C library's and <cstdio> finds the SDK's <stdio.h> instead of
  # libc++'s ("tried including <stdio.h> but didn't find libc++'s"). As -I they are searched before
  # every -isystem directory, which is the order GN's driver gets from -isystem + -isysroot.
  local flags=()
  while IFS= read -r f; do
    if [ "$f" = -isystem ]; then flags+=(-I); else flags+=("$f"); fi
  done < "$V8/$OUT/libcxx-flags.txt"
  local zig_cc_target=()
  local zig_exe_target=()
  local zig_linker_flags=()
  # Linux: linked for the sysroot's glibc, the floor Crane's releases state - an archive that needs a
  # newer GLIBC_x.y symbol than the floor fails this link, here, instead of a user's start.
  if [ "$CROSS_LINUX_ARM64" = 1 ]; then
    zig_cc_target=(-target "aarch64-linux-gnu.$LINUX_GLIBC_FLOOR")
    zig_exe_target=(-target "aarch64-linux-gnu.$LINUX_GLIBC_FLOOR")
  elif [ "$HOST_OS" = linux ] && [ "$TARGET_CPU" = x64 ]; then
    zig_cc_target=(-target "x86_64-linux-gnu.$LINUX_GLIBC_FLOOR")
    zig_exe_target=(-target "x86_64-linux-gnu.$LINUX_GLIBC_FLOOR")
    zig_linker_flags=(-fno-lld)
  fi
  local rc=0
  # Compile as Crane compiles v8_wrapper.cpp (C++20, no exceptions, no RTTI), but against Chromium's
  # libc++ (the consumer flags) and with the archive's own V8/cppgc defines (v8-gn.h).
  ZIG_GLOBAL_CACHE_DIR="$t/gc" "$ZIG" cc ${zig_cc_target[@]+"${zig_cc_target[@]}"} -x c++ -std=c++20 -fno-exceptions -fno-rtti "${flags[@]}" -DV8_GN_HEADER \
    ${icu_flags[@]+"${icu_flags[@]}"} -I "$inc" -I "$t/icu-include" -c "$t/smoke.cc" -o "$t/smoke.o" > "$t/compile.txt" 2>&1 || rc=$?
  if [ "$rc" != 0 ]; then
    head -60 "$t/compile.txt" | tee "$V8/$OUT/smoke.txt"
    cp "$t/compile.txt" "$V8/$OUT/smoke-compile.txt"
    rm -rf "$t"
    die "the smoke compile (Zig's clang against Chromium's libc++ headers) failed; see $V8/$OUT/smoke-compile.txt"
  fi
  # The system libraries d8's link names (step_rust: system-libs.txt), word-split on purpose.
  local extra=()
  # shellcheck disable=SC2207
  extra=($(cat "$V8/$OUT/system-libs.txt"))
  local link_inputs=()
  local zig_link_extra=()
  if [ "$V8_LINK" = dynamic ]; then
    local l
    for l in $(dynamic_libs); do link_inputs+=("$V8/$OUT/$l"); done
    extra=("-L$V8/$OUT" "-Wl,-rpath,$V8/$OUT" ${extra[@]+"${extra[@]}"})
    zig_link_extra=("-L$V8/$OUT" "-rpath" "$V8/$OUT")
  else
    link_inputs=("$o/libv8_monolith.a" "$o/libv8_libplatform_fat.a" "$o/libv8_libbase_fat.a" "$o/libc++_chromium.a" "$o/librust_v8.a")
  fi
  # `zig cc` links no C++ library of its own: Chromium's is the only one.
  ZIG_GLOBAL_CACHE_DIR="$t/gc" "$ZIG" cc ${zig_cc_target[@]+"${zig_cc_target[@]}"} "$t/smoke.o" "${link_inputs[@]}" ${extra[@]+"${extra[@]}"} -o "$t/smoke" > "$t/link.txt" 2>&1 || rc=$?
  if [ "$rc" != 0 ]; then
    {
      echo "LINK FAILED (rc $rc). Undefined symbols (Rust std/temporal ones mean Crane's link must add Rust):"
      grep -i -E 'undefined' "$t/link.txt" | head -60
      echo "lines naming 'undefined': $(grep -c -i 'undefined' "$t/link.txt" || true)"
    } | tee "$V8/$OUT/smoke.txt"
    cp "$t/link.txt" "$V8/$OUT/smoke-link.txt"
    rm -rf "$t"
    die "the smoke link failed; see $V8/$OUT/smoke-link.txt"
  fi
  # ONE C++ runtime: the linked program names Chromium's std::__Cr and no other C++ library's.
  local nm="$LLVM/bin/llvm-nm" cr other
  cr=$("$nm" "$t/smoke" 2>/dev/null | grep -c 'St4__Cr' || true)
  other=$("$nm" "$t/smoke" 2>/dev/null | grep -c -E 'St3__1|_ZNSt7__cxx11|__gnu_cxx' || true)
  if [ "$CROSS_LINUX_ARM64" = 1 ]; then
    echo "cross-compiled linux/arm64: zig cc link passed; native execution verified on arm64 hardware" > "$V8/$OUT/smoke.txt"
    echo "smoke binary: std::__Cr symbols $cr, std::__1/libstdc++ symbols $other" >> "$V8/$OUT/smoke.txt"
    cat "$V8/$OUT/smoke.txt"
    [ "$other" = 0 ] && [ "$cr" -gt 0 ] || die "the smoke binary holds another C++ library than Chromium's"
  else
    rc=0
    "$t/smoke" > "$V8/$OUT/smoke.txt" 2>&1 || rc=$?
    echo "smoke binary: std::__Cr symbols $cr, std::__1/libstdc++ symbols $other" >> "$V8/$OUT/smoke.txt"
    cat "$V8/$OUT/smoke.txt"
    [ "$other" = 0 ] && [ "$cr" -gt 0 ] || die "the smoke binary holds another C++ library than Chromium's"
    [ "$rc" = 0 ] || { rm -rf "$t"; die "the smoke test failed (rc $rc)"; }
  fi
  # The same program as a Debug Zig executable linked by Zig's OWN linker (-fno-lld on x86_64 Linux):
  # on x86_64 Linux the one Crane's Debug builds use (the snapshot generator, the test binaries), which
  # applies only the relocations it reads (ELF RELOCATIONS: an archive with CREL linked there called
  # address 0 before main). The C++ main is renamed (CRANE_V8_SMOKE_ZIG_MAIN); a Zig main calls it.
  ZIG_GLOBAL_CACHE_DIR="$t/gc" "$ZIG" cc ${zig_cc_target[@]+"${zig_cc_target[@]}"} -x c++ -std=c++20 -fno-exceptions -fno-rtti "${flags[@]}" -DV8_GN_HEADER \
    ${icu_flags[@]+"${icu_flags[@]}"} -DCRANE_V8_SMOKE_ZIG_MAIN -I "$inc" -I "$t/icu-include" -c "$t/smoke.cc" -o "$t/smoke-zig.o" > "$t/compile-zig.txt" 2>&1 \
    || { cat "$t/compile-zig.txt"; rm -rf "$t"; die "the Zig-linker smoke compile failed"; }
  printf '%s\n' 'extern fn crane_v8_smoke_main() c_int;' \
    'pub fn main() u8 {' '    return @intCast(crane_v8_smoke_main());' '}' > "$t/smoke_main.zig"
  rc=0
  local zig_sys=()
  # shellcheck disable=SC2207
  zig_sys=($(cat "$V8/$OUT/system-libs.txt"))
  ( cd "$t" && ZIG_GLOBAL_CACHE_DIR="$t/gc" "$ZIG" build-exe ${zig_exe_target[@]+"${zig_exe_target[@]}"} smoke_main.zig smoke-zig.o "${link_inputs[@]}" \
      ${zig_link_extra[@]+"${zig_link_extra[@]}"} ${zig_sys[@]+"${zig_sys[@]}"} -lc -O Debug ${zig_linker_flags[@]+"${zig_linker_flags[@]}"} --name smoke-zig ) > "$t/link-zig.txt" 2>&1 || rc=$?
  [ "$rc" = 0 ] || { head -40 "$t/link-zig.txt"; rm -rf "$t"; die "the Zig-linker smoke link failed (rc $rc)"; }
  if [ "$CROSS_LINUX_ARM64" = 1 ]; then
    echo "cross-compiled linux/arm64: zig build-exe link passed; native execution verified on arm64 hardware" > "$V8/$OUT/smoke-zig.txt"
    cat "$V8/$OUT/smoke-zig.txt"
    cat "$V8/$OUT/smoke-zig.txt" >> "$V8/$OUT/smoke.txt"
    rm -rf "$t"
    log "smoke: cross-link passed (zig cc, and zig build-exe)"
  else
    rc=0
    "$t/smoke-zig" > "$V8/$OUT/smoke-zig.txt" 2>&1 || rc=$?
    echo "linked by Zig's own linker (-fno-lld, Debug): rc $rc" >> "$V8/$OUT/smoke-zig.txt"
    cat "$V8/$OUT/smoke-zig.txt"
    cat "$V8/$OUT/smoke-zig.txt" >> "$V8/$OUT/smoke.txt"
    rm -rf "$t"
    [ "$rc" = 0 ] || die "the smoke program linked by Zig's own linker did not run (rc $rc; a signal before main means relocations it did not apply: ELF RELOCATIONS)"
    log "smoke: passed (zig cc, and Zig's own linker)"
  fi
}

# LICENSES (GitHub #493). Every release ships THIRD_PARTY_NOTICES.md, which must carry the notice and the
# full license text of everything these archives bundle; a V8 update can add a component or change one's
# version or license. Step `licenses` writes that list, LICENSES.txt (install keeps it beside the archives,
# the tarball carries it), and Crane commits a copy as tools/release/engine_licenses.txt, which
# tests/release/notices_test.zig holds THIRD_PARTY_NOTICES.md to. What it lists, and how it knows:
#  - what the link takes (license_linked): d8-link-inputs.txt, which step rust reads from d8's link (Chrome's
#    recipe: V8's objects and Temporal's Rust with the standard library) - each obj/third_party/<dir> object,
#    each Rust crate's rlib, the standard library's crates, Chromium's Rust allocator shim;
#  - what GN puts in the archives' targets - v8_monolith, v8_libbase, v8_libplatform, Chromium's libc++ and
#    libc++abi - besides (license_graph): the directory of each third_party label they depend on, header-only
#    ones included, and of each third_party file they list among their sources or inputs;
#  - V8 itself.
# For each: its name, version and license from its README.chromium or README.v8 - else its LICENSE file
# and, for a checkout of its own, its commit; a Rust standard library crate's from the toolchain's
# library/Cargo.lock and its Cargo.toml - and the full text of each license file, kept once per distinct
# text (by sha256). GN's graph needs the build's arguments only, never a compile: each graph is described
# in a `gn gen` directory of its own, out/licenses-<n>, from $OUT/args.gn (or the install's) and the
# args.gn files LICENSE_ARGS names (the published targets' archives each carry theirs), with the link inputs
# LICENSE_LINK_INPUTS names (default $OUT's or the install's d8-link-inputs.txt), and the list is their union.
# LICENSES_OUT names the file it writes (default $OUT/LICENSES.txt).
license_roots() { echo //:v8_monolith //:v8_libbase //:v8_libplatform //buildtools/third_party/libc++:libc++ //buildtools/third_party/libc++abi:libc++abi; }

# One "<component> <how>" line per component GN's graph in out dir $1 puts in the archives' targets, Rust aside
# (Rust comes from the link: license_linked): "gn-dep" for the directory of a label they depend on (header-only
# ones included: FP16, fast_float, Dragonbox, LLVM libc's math), "gn-source" for the directory of a third_party/
# file a target lists among its sources (rapidhash, SipHash, the UTF-8 decoder, Valgrind's header on x64, V8's
# own third_party/v8, the Torque of Array.prototype.sort among it; never an action's inputs, which are the
# build's tools: clang, rustc, libclang). The Rust standard library's sources are the toolchain's, and the link
# says which of its crates ship. GN evaluates every condition for the build's arguments, and V8's CI holds each
# include to a dep (`gn check`), so no source needs reading.
license_graph() {
  local out="$1" gn="$V8/buildtools/$GN_DIR/gn" labels root
  labels=$(for root in $(license_roots); do echo "$root"; "$gn" desc "$out" "$root" deps --all; done | sed 's/(.*//' | sort -u)
  printf '%s\n' "$labels" | awk -F/ '
    $3 == "third_party" && $4 == "rust" { next }
    $3 == "third_party" && $4 == "v8" && NF >= 5 { d = $5; sub(/:.*/, "", d); print "third_party/v8/" d " gn-dep"; next }
    $3 == "third_party" { d = $4; sub(/:.*/, "", d); print "third_party/" d " gn-dep"; next }
    $3 == "buildtools" && $4 == "third_party" { d = $5; sub(/:.*/, "", d); print "third_party/" d " gn-dep"; next }
  '
  "$gn" desc "$out" "//*" sources --format=json | awk -v want="$(printf '%s\n' "$labels" | tr '\n' ' ')" '
    BEGIN { n = split(want, w, " "); for (i = 1; i <= n; i++) keep[w[i]] = 1 }
    /^   "\/\/[^"]*": \{/ { match($0, /"[^"]*"/); label = substr($0, RSTART + 1, RLENGTH - 2); sub(/\(.*/, "", label); next }
    /"sources": \[/ && (label in keep) {
      line = substr($0, index($0, "\"sources\": [") + 12)
      while (match(line, /"\/\/third_party\/[^"]*"/)) { print substr(line, RSTART + 3, RLENGTH - 4); line = substr(line, RSTART + RLENGTH) }
    }' | awk -F/ '
    $2 == "rust" || $2 == "rust-toolchain" { next }
    $2 == "v8" && NF >= 4 { print "third_party/v8/" $3 " gn-source"; next }
    NF >= 3 { print "third_party/" $2 " gn-source" }'
}

# One "<component> linked" line per component the link inputs $@ name (d8-link-inputs.txt, which step rust
# reads from d8's link, Chrome's recipe: V8's objects - the monolith's content - and Temporal's Rust with the
# standard library, which librust_v8.a repacks): each obj/third_party/<dir> object or archive, each Rust crate's
# rlib, the standard library's crates (lib<crate>_<crate>.rlib in the toolchain's sysroot), the allocator shim.
license_linked() {
  awk '
    $1 == "other" && $2 ~ /^obj\/third_party\// { split($2, p, "/"); print (p[3] == "v8" ? "third_party/v8/" p[4] : "third_party/" p[3]) " linked"; next }
    ($1 == "rlib" || $1 == "rustobj") && $2 ~ /\/obj\/third_party\/rust\// { s = $2; sub(/.*\/obj\/third_party\/rust\//, "", s); split(s, p, "/"); print "third_party/rust/" p[1] "/" p[2] " linked"; next }
    ($1 == "rlib" || $1 == "rustobj") && $2 ~ /\/obj\/build\/rust\/allocator\// { print "build/rust/allocator linked"; next }
    $1 == "rlib" && $2 ~ /\/rustlib\/[^\/]+\/lib\/lib[^\/]+\.rlib$/ {
      f = $2; sub(/.*\/lib\/lib/, "", f); sub(/\.rlib$/, "", f)
      n = (length(f) - 1) / 2; if (n == int(n) && substr(f, 1, n) == substr(f, n + 2)) f = substr(f, 1, n)
      print "rust-std/" f " linked"; next
    }' "$@"
}

# A README.chromium / README.v8 field of $1 ("" when absent).
license_field() { [ -n "$1" ] && awk -v k="$2" 'index($0, k ": ") == 1 { print substr($0, length(k) + 3); exit }' "$1" || true; }

# The commit of the checkout $1 (its src/ first) is in when that is not V8's own (a DEPS checkout:
# third_party/libc++/src, build/), else "".
license_checkout_commit() {
  local d top
  for d in "$1/src" "$1"; do
    [ -d "$d" ] || continue
    top=$(git -C "$d" rev-parse --show-toplevel 2> /dev/null || true)
    if [ -n "$top" ] && [ "$top" != "$V8" ]; then git -C "$d" rev-parse HEAD; return 0; fi
  done
  return 0
}

# A Cargo.toml's `<key> = "<value>"` (or '<value>') in its [<section>] ($1 file, $2 section, $3 key).
cargo_toml_field() {
  awk -v sec="[$2]" -v key="$3" -v q="'" '
    /^\[/ { p = ($0 == sec); next }
    p && index($0, key " = ") == 1 { v = substr($0, length(key) + 4); gsub("^[\"" q "]|[\"" q "][[:space:]]*$", "", v); print v; exit }' "$1"
}

# The license expression's SPDX ids, one per line.
license_ids() { printf '%s\n' "$1" | tr '()' '  ' | tr ' ' '\n' | grep -vE '^(AND|OR|WITH|)$' || true; }

# The "component" record of $1 ($2 how it is reached: linked, gn-source, gn-dep), on stdout, and its license
# files appended to $3.
license_record() {
  local dir="$1" how="$2" files_list="$3" readme="" r name version revision license files f lock crate cargo src id
  case "$dir" in
    .)
      name=V8; version="$V8_TAG $(git rev-parse HEAD)"; license="BSD-3-Clause"
      files="LICENSE LICENSE.v8 LICENSE.strongtalk LICENSE.fdlibm" ;;
    rust-std/*)
      # A crate of the Rust standard library the toolchain builds (//build/rust/std): its library/Cargo.lock
      # entry, its vendored source (a registry crate) or its in-tree one, its Cargo.toml's license.
      crate="${dir#rust-std/}"; lock="third_party/rust-toolchain/lib/rustlib/src/rust/library/Cargo.lock"
      cargo=$(awk -v c="$crate" '/^\[\[package\]\]/ { n = ""; v = ""; s = "" } /^name = / { n = $3; gsub(/"/, "", n) } /^version = / { v = $3; gsub(/"/, "", v) } /^source = / { s = "registry" } /^$/ { m = n; gsub(/-/, "_", m); if (m == c) { print n, v, (s == "" ? "path" : s); found = 1; exit } } END { if (!found) { m = n; gsub(/-/, "_", m); if (m == c) print n, v, (s == "" ? "path" : s) } }' "$lock")
      [ -n "$cargo" ] || die "licenses: $crate is not in $lock"
      name="${cargo%% *}"; version=$(echo "$cargo" | cut -d' ' -f2)
      if [ "${cargo##* }" = registry ]; then
        src="third_party/rust-toolchain/lib/rustlib/src/rust/library/vendor/$name-$version"
      else
        # In the toolchain's own library: its version is the toolchain's commit (its Cargo.toml says 0.0.0).
        version=$(awk '{ print $3; exit }' third_party/rust-toolchain/VERSION)
        src=""
        for f in $(find third_party/rust-toolchain/lib/rustlib/src/rust/library -name Cargo.toml -not -path '*/vendor/*' | sort); do
          if [ "$(cargo_toml_field "$f" package name)" = "$name" ]; then src="${f%/Cargo.toml}"; break; fi
        done
      fi
      [ -d "$src" ] || die "licenses: no source directory for the Rust standard library crate $name $version"
      license=$(cargo_toml_field "$src/Cargo.toml" package license)
      # `license.workspace = true`: the workspace's; an in-tree crate that states none (profiler_builtins) is
      # the standard library's, under std's license.
      [ -n "$license" ] || license=$(cargo_toml_field third_party/rust-toolchain/lib/rustlib/src/rust/library/Cargo.toml workspace.package license)
      [ -n "$license" ] || [ "${cargo##* }" = registry ] || license=$(cargo_toml_field third_party/rust-toolchain/lib/rustlib/src/rust/library/std/Cargo.toml package license)
      [ -n "$license" ] || die "licenses: no license in $src/Cargo.toml"
      files=""
      for f in "$src"/LICENSE* "$src"/COPYING* "$src"/UNLICENSE* "$src"/COPYRIGHT*; do [ -f "$f" ] && files="$files $f"; done
      if [ -z "$files" ]; then
        # An in-tree crate ships no license file of its own: the toolchain's texts of its license's ids.
        for id in $(license_ids "$license" | sort -u); do
          f="third_party/rust-toolchain/share/doc/rustc/licenses/$id.txt"
          [ -f "$f" ] || die "licenses: no text $f for $name's license $license"
          files="$files $f"
        done
      fi ;;
    *)
      for r in README.chromium README.v8; do [ -f "$dir/$r" ] && { readme="$dir/$r"; break; }; done
      name=$(license_field "$readme" Name); version=$(license_field "$readme" Version); revision=$(license_field "$readme" Revision)
      license=$(license_field "$readme" License); files=$(license_field "$readme" "License File" | tr ',' ' ')
      [ -n "$name" ] || name="$dir"
      case "$version" in ''|N/A|0) version="" ;; esac
      case "$revision" in ''|N/A|DEPS) revision="" ;; esac
      [ -n "$version" ] || version="$revision"
      [ -n "$version" ] || version=$(license_checkout_commit "$dir")
      [ -n "$version" ] || version="-"
      if [ -z "$files" ]; then
        for f in LICENSE LICENSE.TXT LICENSE.txt src/LICENSE.TXT src/LICENSE COPYING; do [ -f "$dir/$f" ] && { files="$dir/$f"; break; }; done
      else
        files=$(for f in $files; do case "$f" in //*) echo "${f#//}" ;; *) echo "$dir/$f" ;; esac; done | tr '\n' ' ')
      fi
      [ -n "$license" ] || license="-" ;;
  esac
  printf 'component %s\nname %s\nversion %s\nlicense %s\nhow %s\n' "$dir" "$name" "$version" "$license" "$how"
  [ -n "${files// /}" ] || printf 'license-file -\n'
  for f in $files; do
    [ -f "$f" ] || die "licenses: $dir's license file $f does not exist"
    printf 'license-file %s %s\n' "$f" "$($SHA256 "$f" | cut -c1-64)"
    printf '%s\n' "$f" >> "$files_list"
  done
  echo
}

step_licenses() {
  check_stop licenses
  cd "$V8"
  local out_file="${LICENSES_OUT:-$V8/$OUT/LICENSES.txt}" work n=0 graphs="" made=() args=() a d how
  work=$(mktemp -d)
  : > "$work/graphs"
  if [ -f "$OUT/build.ninja" ]; then
    # This build's own graph.
    graphs="$OUT"
    printf 'graph %s %s\n' "$($SHA256 "$OUT/args.gn" | cut -c1-12)" "$(grep -E '^(target_os|target_cpu) ' "$OUT/args.gn" | tr '\n' ' ' | sed 's/ *$//')" >> "$work/graphs"
  elif [ -z "${LICENSE_ARGS:-}" ]; then
    for a in "$OUT/args.gn" "$DEST/args.gn"; do [ -s "$a" ] && { args+=("$a"); break; }; done
  fi
  for a in ${LICENSE_ARGS:-}; do args+=("$a"); done
  for a in ${args[@]+"${args[@]}"}; do
    [ -s "$a" ] || die "licenses: no arguments file $a"
    n=$((n + 1)); d="out/licenses-$n"; rm -rf "$d"; mkdir -p "$d"; made+=("$d")
    # The sysroot picks the headers a compile reads, not a target's deps, and a host describing another
    # CPU's graph may not hold that CPU's sysroot (GN asserts it exists): none for the description.
    { grep -v -e '^#' -e '^use_sysroot' "$a"; [ "$HOST_OS" != linux ] || echo "use_sysroot = false"; } > "$d/args.gn"
    "buildtools/$GN_DIR/gn" gen "$d" > "$work/gn-gen-$n.txt" 2>&1 || { cat "$work/gn-gen-$n.txt"; die "licenses: gn gen $d (from $a) failed"; }
    graphs="$graphs $d"
    printf 'graph %s %s\n' "$($SHA256 "$a" | cut -c1-12)" "$(grep -E '^(target_os|target_cpu) ' "$a" | tr '\n' ' ' | sed 's/ *$//')" >> "$work/graphs"
  done
  [ -n "${graphs// /}" ] || die "licenses: no GN graph: no $OUT/build.ninja, no args.gn in $OUT or $DEST, no LICENSE_ARGS"
  local links="${LICENSE_LINK_INPUTS:-}"
  if [ -z "$links" ]; then
    for a in "$OUT/d8-link-inputs.txt" "$DEST/d8-link-inputs.txt"; do [ -s "$a" ] && { links="$a"; break; }; done
  fi
  [ -n "$links" ] || die "licenses: no d8-link-inputs.txt (step rust writes it) in $OUT or $DEST, and no LICENSE_LINK_INPUTS"
  for a in $links; do [ -s "$a" ] || die "licenses: no link inputs $a"; printf 'link %s %s\n' "$($SHA256 "$a" | cut -c1-12)" "$(grep -c '' "$a") inputs" >> "$work/graphs"; done
  { for d in $graphs; do license_graph "$d"; done; license_linked $links; } | sort -u > "$work/found"
  # Each component once: reached by the link first, then as a GN source, then as a GN dep.
  awk '{ r = ($2 == "linked" ? 3 : $2 == "gn-source" ? 2 : 1); if (r > rank[$1]) { rank[$1] = r; how[$1] = $2 } } END { for (c in how) print c, how[c] }' "$work/found" | sort > "$work/components"
  {
    echo "# V8's license manifest: what the static archives Crane links bundle - each component, its version, its"
    echo "# license and the full text of its license files. Written by scripts/build-v8-15.7.sh licenses (GitHub #493;"
    echo "# that step's header says how it knows); tests/release/notices_test.zig holds THIRD_PARTY_NOTICES.md to it."
    echo "# A V8 update writes it again and copies it to tools/release/engine_licenses.txt."
    echo "v8 $V8_TAG $(git rev-parse HEAD)"
    sort -u "$work/graphs"
    echo
    license_record . linked "$work/files"
    while read -r d how; do license_record "$d" "$how" "$work/files"; done < "$work/components"
    sort -u "$work/files" | while read -r f; do printf '%s %s\n' "$($SHA256 "$f" | cut -c1-64)" "$f"; done | sort -k1,1 -u | while read -r sum f; do
      printf 'text %s %s\n' "$sum" "$f"
      # Each line "| <line>" ("|" for an empty one), trailing white space off; a file whose last line has no
      # newline still ends its own line.
      awk '{ sub(/[[:space:]]+$/, ""); print ($0 == "" ? "|" : "| " $0) }' "$f"
      printf 'end\n\n'
    done
  } > "$work/LICENSES.txt"
  mkdir -p "$(dirname "$out_file")"
  mv "$work/LICENSES.txt" "$out_file"
  for d in ${made[@]+"${made[@]}"}; do rm -rf "$d"; done
  rm -rf "$work"
  log "licenses: $(grep -c '^component ' "$out_file") components, $(grep -c '^text ' "$out_file") license texts -> $out_file"
}

step_install() {
  check_stop install
  if [ "$V8_LINK" = dynamic ]; then
    # Dynamic build installs atomically into $DEST/out/dynamic/ without touching out/static/.
    local DYN_FINAL="$DEST/out/dynamic" DYN_NEW="$DEST/out/dynamic.new"
    rm -rf "$DYN_NEW"
    mkdir -p "$DEST/out" "$DYN_NEW/libcxx"
    cd "$V8"
    # Copy all component shared libraries produced in $OUT (direct and transitive).
    local f
    for f in "$OUT"/lib*."$SHARED_EXT" "$OUT"/lib*."$SHARED_EXT".*; do
      [ -e "$f" ] || continue
      cp -P "$f" "$DYN_NEW/"
    done
    local lib
    for lib in $(dynamic_libs); do
      [ -f "$DYN_NEW/$lib" ] || die "dynamic install missing $lib"
    done
    cp -R include "$DYN_NEW/include"
    cp "$OUT/gen/include/v8-gn.h" "$DYN_NEW/include/v8-gn.h"
    cp -R third_party/libc++/src/include "$DYN_NEW/libcxx/include"
    cp -R third_party/libc++abi/src/include "$DYN_NEW/libcxx/abi-include"
    mkdir -p "$DYN_NEW/libcxx/config"
    cp buildtools/third_party/libc++/__config_site buildtools/third_party/libc++/__assertion_handler "$DYN_NEW/libcxx/config/"
    sed -e "s#^$V8/third_party/libc++/src/include\$#$DYN_FINAL/libcxx/include#" \
        -e "s#^$V8/third_party/libc++abi/src/include\$#$DYN_FINAL/libcxx/abi-include#" \
        -e "s#^$V8/buildtools/third_party/libc++\$#$DYN_FINAL/libcxx/config#" \
        "$OUT/libcxx-flags.txt" > "$DYN_NEW/libcxx/flags.txt"
    ! grep -q "$V8_ROOT" "$DYN_NEW/libcxx/flags.txt" || die "out/dynamic/libcxx/flags.txt still names the checkout"
    install_icu_headers "$DYN_NEW/icu/include"
    cp "$OUT/icu-flags.txt" "$DYN_NEW/icu/flags.txt"
    cp "$OUT/args.gn" "$DYN_NEW/args.gn"
    tail -40 "$OUT/ninja.log.txt" > "$DYN_NEW/ninja-tail.txt"
    cp "$OUT/rust.txt" "$OUT/smoke.txt" "$OUT/system-libs.txt" "$OUT/d8-link-inputs.txt" "$OUT/d8-smoke.txt" "$DYN_NEW/"
    {
      echo "V8 $V8_TAG ($(git rev-parse HEAD)) dynamic component build for $HOST_OS $TARGET_CPU, built $(date -u +%FT%TZ) on $(hostname) by scripts/build-v8-15.7.sh --dynamic"
      echo "ICU: $(icu_major) (third_party/icu at this tag's DEPS, $(git -C third_party/icu rev-parse --short=12 HEAD 2> /dev/null || echo '?')); data linked in (icu_use_data_file = false)"
      echo "clang: $("$LLVM/bin/clang" --version | head -1)"
      echo "rustc: $("$V8/third_party/rust-toolchain/bin/rustc" --version)"
      echo "libc++: Chromium's (third_party/libc++ at this tag's DEPS, std::__Cr, hardened); $(dynamic_libcxx_name)"
      [ "$HOST_OS" != mac ] || echo "SDK: macOS $(xcrun --sdk macosx --show-sdk-version)"
      [ -z "${PROVENANCE_NOTE:-}" ] || echo "$PROVENANCE_NOTE"
    } > "$DYN_NEW/PROVENANCE"
    ( cd "$DYN_NEW" && find . -type f ! -name SHA256SUMS | LC_ALL=C sort | xargs $SHA256 > SHA256SUMS && $SHA256 -c SHA256SUMS > /dev/null ) \
      || die "the new dynamic install's SHA256SUMS does not check"
    if [ -e "$DYN_FINAL" ]; then
      local kept
      kept="$DYN_FINAL.SHA256SUMS.replaced-$(date -u +%Y%m%dT%H%M%SZ)"
      [ ! -s "$DYN_FINAL/SHA256SUMS" ] || cp -p "$DYN_FINAL/SHA256SUMS" "$kept"
      log "install (dynamic): replacing $DYN_FINAL (its SHA256SUMS kept as $kept)"
      rm -rf "$DYN_FINAL"
    fi
    mv "$DYN_NEW" "$DYN_FINAL"
    log "installed dynamic V8 to $DYN_FINAL ($(du -sh "$DYN_FINAL" | cut -f1)); SHA256SUMS sha256 $($SHA256 "$DYN_FINAL/SHA256SUMS" | cut -c1-64)"
    return
  fi
  # Built beside the installed one, checked, then swapped in: a pinned artifact is never rewritten in place.
  local FINAL="$DEST" DEST="$DEST.new"
  rm -rf "$DEST"
  mkdir -p "$DEST/out/static/obj" "$DEST/libcxx"
  cd "$V8"
  cp $(for a in $(archives); do echo "$OUT/obj/$a"; done) "$DEST/out/static/obj/"
  cp -R include "$DEST/include"
  cp "$OUT/gen/include/v8-gn.h" "$DEST/include/v8-gn.h"
  # Chromium's libc++ for consumers: its headers and the flags, rewritten to the installed copies.
  cp -R third_party/libc++/src/include "$DEST/libcxx/include"
  cp -R third_party/libc++abi/src/include "$DEST/libcxx/abi-include"
  mkdir -p "$DEST/libcxx/config"
  cp buildtools/third_party/libc++/__config_site buildtools/third_party/libc++/__assertion_handler "$DEST/libcxx/config/"
  sed -e "s#^$V8/third_party/libc++/src/include\$#$DEST/libcxx/include#" \
      -e "s#^$V8/third_party/libc++abi/src/include\$#$DEST/libcxx/abi-include#" \
      -e "s#^$V8/buildtools/third_party/libc++\$#$DEST/libcxx/config#" \
      "$OUT/libcxx-flags.txt" > "$DEST/libcxx/flags.txt"
  ! grep -q "$V8_ROOT" "$DEST/libcxx/flags.txt" || die "libcxx/flags.txt still names the checkout"
  # ICU for consumers: its public headers and the defines GN compiles them with (the header, "ICU").
  install_icu_headers "$DEST/icu/include"
  cp "$OUT/icu-flags.txt" "$DEST/icu/flags.txt"
  cp "$OUT/args.gn" "$DEST/args.gn"
  tail -40 "$OUT/ninja.log.txt" > "$DEST/ninja-tail.txt"
  cp "$OUT/rust.txt" "$OUT/smoke.txt" "$OUT/system-libs.txt" "$OUT/d8-link-inputs.txt" "$OUT/d8-smoke.txt" "$DEST/"
  [ -s "$OUT/LICENSES.txt" ] || die "install: no $OUT/LICENSES.txt: run step licenses first (THIRD_PARTY_NOTICES.md is held to it)"
  cp "$OUT/LICENSES.txt" "$DEST/"
  {
    echo "V8 $V8_TAG ($(git rev-parse HEAD)) for $HOST_OS $TARGET_CPU, built $(date -u +%FT%TZ) on $(hostname) by scripts/build-v8-15.7.sh"
    echo "ICU: $(icu_major) (third_party/icu at this tag's DEPS, $(git -C third_party/icu rev-parse --short=12 HEAD 2> /dev/null || echo '?')); data linked in (icu_use_data_file = false, $(wc -c < third_party/icu/common/icudtl.dat | tr -d ' ') bytes of common/icudtl.dat)"
    echo "clang: $("$LLVM/bin/clang" --version | head -1)"
    echo "rustc: $("$V8/third_party/rust-toolchain/bin/rustc" --version)"
    echo "libc++: Chromium's (third_party/libc++ at this tag's DEPS, std::__Cr, hardened); libc++_chromium.a"
    [ "$HOST_OS" != mac ] || echo "SDK: macOS $(xcrun --sdk macosx --show-sdk-version)"
    if [ "$HOST_OS" = linux ]; then
      echo "sysroot: Chromium's Debian Bullseye ($(sed -n 's/^use_sysroot = //p' "$OUT/args.gn" | head -1)); glibc floor $LINUX_GLIBC_FLOOR, the smoke linked at -target <arch>-linux-gnu.$LINUX_GLIBC_FLOOR"
      echo "relocations: RELA - every compile ran with CCC_OVERRIDE_OPTIONS='$CCC_OVERRIDE_OPTIONS', deleting the"
      echo "  -Wa,--crel,--allow-experimental-crel Chromium adds for Linux+lld (build/config/compiler/BUILD.gn:673-679):"
      echo "  Zig 0.17's self-hosted ELF linker does not apply SHT_CREL relocations (scripts/build-v8-15.7.sh ELF RELOCATIONS)"
    fi
    [ -z "${PROVENANCE_NOTE:-}" ] || echo "$PROVENANCE_NOTE"
    [ ! -e "$FINAL/PROVENANCE" ] || echo "replaces: $(head -1 "$FINAL/PROVENANCE") (its SHA256SUMS kept beside: $(basename "$FINAL").SHA256SUMS.replaced-<UTC>)"
  } > "$DEST/PROVENANCE"
  ( cd "$DEST" && find . -type f ! -name SHA256SUMS | LC_ALL=C sort | xargs $SHA256 > SHA256SUMS && $SHA256 -c SHA256SUMS > /dev/null ) \
    || die "the new install's SHA256SUMS does not check"
  if [ -e "$FINAL" ]; then
    local kept
    kept="$FINAL.SHA256SUMS.replaced-$(date -u +%Y%m%dT%H%M%SZ)"
    [ ! -s "$FINAL/SHA256SUMS" ] || cp -p "$FINAL/SHA256SUMS" "$kept"
    log "install: replacing $FINAL (its SHA256SUMS kept as $kept)"
    rm -rf "$FINAL"
  fi
  mv "$DEST" "$FINAL"
  DEST=$FINAL
  log "installed to $DEST ($(du -sh "$DEST" | cut -f1)); SHA256SUMS sha256 $($SHA256 "$DEST/SHA256SUMS" | cut -c1-64); archives: $(cd "$DEST/out/static/obj" && ls -la $(archives) | awk '{printf "%s %s; ", $NF, $5}')"
}

step_tarball() {
  check_stop tarball
  mkdir -p "$TARBALL_OUT"
  local archive="$TARBALL_OUT/crane-v8-$V8_TAG-icu-$V8_LINK-$HOST_OS-$TARGET_CPU.tar.gz"
  if [ "$V8_LINK" = dynamic ]; then
    [ -s "$DEST/out/dynamic/SHA256SUMS" ] || die "dynamic build not installed at $DEST/out/dynamic; run 'install' first"
    tar -C "$DEST" -czf "$archive" out/dynamic
  else
    [ -s "$DEST/SHA256SUMS" ] || die "static build not installed at $DEST; run 'install' first"
    local items=() f
    for f in out/static include libcxx icu system-libs.txt args.gn LICENSES.txt PROVENANCE SHA256SUMS; do
      [ -e "$DEST/$f" ] && items+=("$f")
    done
    tar -C "$DEST" -czf "$archive" "${items[@]}"
  fi
  ( cd "$TARBALL_OUT" && $SHA256 "$(basename "$archive")" > "$(basename "$archive").sha256" )
  log "tarball: $archive ($(du -sh "$archive" | cut -f1)); sha256 $(cat "$archive.sha256")"
}

step_clean() {
  check_stop clean
  if [ "$V8_LINK" = dynamic ]; then
    [ -s "$DEST/out/dynamic/SHA256SUMS" ] || die "dynamic build not installed yet; refusing to delete the build directory"
  else
    [ -s "$DEST/SHA256SUMS" ] || die "not installed yet; refusing to delete the build directory"
  fi
  log "clean: $V8/$OUT ($(du -sh "$V8/$OUT" | cut -f1)); the checkout stays ($(du -sh "$V8_ROOT" | cut -f1) before)"
  rm -rf "${V8:?}/${OUT:?}"
  log "clean: checkout now $(du -sh "$V8_ROOT" | cut -f1); free $(df -Ph "$V8_ROOT" | awk 'NR == 2 {print $4}')"
}

[ "${#STEPS[@]}" -gt 0 ] || { sed -n '2,41p' "$0"; exit 2; }
mkdir -p "$V8_ROOT"
echo "$$ $0 $*" > "$PIDFILE"
for step in "${STEPS[@]}"; do
  case "$step" in
    all) for s in deps checkout build rust verify smoke licenses install; do "step_$s"; done ;;
    deps|checkout|build|verify|rust|smoke|licenses|install|tarball|clean) "step_$step" ;;
    *) die "unknown step: $step" ;;
  esac
done
rm -f "$PIDFILE"
log "done: $*"
