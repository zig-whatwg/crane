# Debugging: A hardened-runtime failure reproduces with an ad-hoc signature, on each architecture

**Date**: 2026-12-15
**Lesson**: A crash that only the Developer-ID-signed program shows is a hardened-runtime entitlement question, and `codesign --force --options runtime --entitlements <plist> -s -` reproduces it and finds the missing entitlement without the release keychain - on every architecture the release ships, because they differ.

**Why**: Notarization requires the hardened runtime, and the hardened runtime refuses writable-and-executable memory unless an entitlement allows it. V8 maps its code range read-write-execute. On macos-arm64 the memory is MAP_JIT and `com.apple.security.cs.allow-jit` is enough; Crane's macos-x86_64 program maps it without MAP_JIT and needs `com.apple.security.cs.allow-unsigned-executable-memory` as well (why: GitHub #495). An unsigned build, an ad-hoc signature without `--options runtime`, the debug tests and the WPT runner never run under the hardened runtime, so none of them can see it.

**What Happened**: The 0.1 release dry run (lane rel02) signed and notarized both macOS programs: notarytool answered Accepted, `codesign --verify --strict` passed and spctl accepted both. Then the smoke of the SIGNED macos-x86_64 program aborted at start: `# Check failed: 12 == (*__error()).` in `v8::base::OS::SetPermissions` <- `v8::internal::CodeRange::InitReservation` (mprotect refused, not ENOMEM). The same program unsigned had printed `ran 42` a minute earlier, and macos-arm64's signed program passed. rel01 had unit-tested the signing path with the entitlement V8's arm64 JIT needs, and no Mac had run a signed x86_64 program.

**Fix**:
1. On the signing host, copy the built program and sign copies ad hoc, one per entitlement set - no keychain, no notarization:
   `codesign --force -s - crane-none`, then `codesign --force --options runtime --entitlements jit.plist -s - crane-jit`, then the same with `jit-unsigned.plist` (allow-jit plus allow-unsigned-executable-memory).
2. Run each on the smoke page, and on a JIT-heavy page with a WebAssembly instance, for each architecture (x86_64 under Rosetta). Here: no runtime ran; runtime + allow-jit aborted on x86_64 only; runtime + both ran on both.
3. Put the smallest set that runs into `tools/release/crane.entitlements`, pinned by `tests/release/signing_test.zig`, and prove it with a release dry run, whose SIGNED smoke runs on both targets.

**Takeaway**: **The signing path is tested only by a signed program running, on every architecture: an ad-hoc signature with `--options runtime` puts the hardened runtime in front of a program in seconds, without the keychain, and turns "crashes only when notarized" into a bisection over entitlements.**
