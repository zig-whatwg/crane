# Architecture: A host tool linked like the target's programs cannot exist in a cross build

**Date**: 2026-12-05
**Lesson**: A build-time tool built for the host but linked with the target's link recipe (the engine's archives, the kit's libraries) only links when host and target agree. In a cross build, nothing may reach it. A new input edge (here #105's "every Run step that names an engine-linked artifact declares the startup data") can pull it in through a step that never ran the engine.

**Why**: In src/runtime/engines/v8/engine_build.zig, addStartupData built `snapshotGenerator(b, b.graph.host, ...)` for the tests' snapshot and linked it with `request.link`: -Dv8-dir's archives and the kit libraries built for -Dtarget. Before GitHub #105, only test and manual steps reached that generator, and a release build ran none of them. #105's build.zig declareStartupInputs then made every Run step whose argv names an engine-linked artifact declare the tests' blob. The release binary's `dsymutil` passes the binary with addArtifactArg, so it now depended on the host generator.

**What Happened**: The macos-x86_64 nightly of 2026-12-05, cross-built on arm64 chat.local, failed: `dsymutil crane-nightly <- run exe snapshot_generator <- compile exe snapshot_generator debug native: 2731 errors`, "invalid cpu architecture: x86_64". Every target archive appeared (libv8_monolith 1,819 lines, libcurl, mbedTLS, jpeg, brotli...), not the one library the alert named. The 12-04 nightly predated #105 (64576a980 is not in 11515eab1). A cross build's tests run the target's code (Rosetta 2, qemu-user), so they restore the target's snapshot anyway. A host-built tests' snapshot was wrong for them even where it linked.

**Fix**:
1. Every generator run (the products', the tests', the manual step's) uses productGenerator's exe. That is the host exe in a native build, and the target's in a same-OS cross build. The host generator is then compiled only where it can link (queue 243, lane relfix1).
2. Proof: the nightly's exact `zig build crane-release -Dtarget=x86_64-macos.13.0 ...`. At main it gave 2731 errors. With the fix, 0 errors and 0 host-generator compiles. Then the release tool's `build-target macos-x86_64` in /opt/crane: built, smoke ran 42 under Rosetta, scan clean.
3. A host without Rosetta 2 (chat2) fails any x86_64 generator run with InvalidExe. Run the end-to-end proof where the nightly runs. Copying the 149 MB V8 archive directory let the compile half run elsewhere while that host was in a timed window.

**Takeaway**: **When a build graph gains an edge, ask which artifacts a cross build now reaches. A host tool linked with the target's libraries is only valid when host and target are the same machine. Name the target's generator for everything that runs the target's code.** (A gate that cross-builds a release target catches this class: queue 244.)
