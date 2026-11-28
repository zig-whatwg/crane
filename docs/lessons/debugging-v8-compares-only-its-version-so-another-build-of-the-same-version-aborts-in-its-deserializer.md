# Debugging: V8 compares only its version, so another build of the same version aborts in its deserializer

**Date**: 2026-11-27
**Lesson**: A startup snapshot made by another V8 build of the SAME version - a component (dynamic) build's beside a static build, or another architecture's - passes V8's own check (src/snapshot/snapshot.cc SnapshotImpl::CheckVersion compares only the version string) and Crane's reference-count stamp, and then aborts the process inside V8: "Check failed: table->address(index) == table->address(encoded_index)" in StartupDeserializer::DeserializeAndCheckExternalReferenceTable. Stamp the engine build's identity into the blob and refuse a mismatch before V8 sees it.

**Why**: The stamp (snapshot_loader.zig) guarded the embedder's callback table by its count - a proxy for "the same Crane build" - and left V8's side to V8. V8 cannot tell two builds of 15.7.112.43 apart, and its external reference table differs between them. Chromium avoids the case by packaging, not by checking: gin/v8_initializer.cc V8Initializer::LoadV8Snapshot reads snapshot_blob.bin only from the executable's own directory (GetV8FilePath, DIR_ASSETS). Crane's process.zig also searched the current directory (zig-out/bin, ., ..), so any stray blob there was offered to V8.

**What Happened**: Lane rel2's macOS gate ran `zig build test` in a mirror whose zig-out/bin still held the whatwg_snapshot.bin of a `-Dv8-link=dynamic` build made one step earlier. 309 tests failed, every one in Browser start-up, with the CHECK above (the same count of external references: the same Crane source). The run before it, in a fresh mirror, had passed. Main's ruling (2026-11-27): a user with an old snapshot beside the binary or in the cwd would hit the same crash - it must never be a CHECK crash.

**Fix**:
1. engine_build.zig `engineBuildId`: the SHA-256 of the linked archive set's SHA256SUMS (a tracked input of the configure), given to the generator and every program through the adapter's options.
2. The stamp `CRANESN2` carries it; the loader refuses an old stamp, another engine build's or another table's blob with a warning naming both ids, and the process starts without a snapshot.
3. The CLI and the console read only the snapshot beside their own executable, and warn, with the path, when they start without one.
4. In a gate, clear zig-out before a test step that follows a build of another V8 (tests/AGENTS.md's snapshot-per-runner rule, testing-compare-two-runners-only-with-each-runner-s-own-snapshot.md).

**Takeaway**: **A version string is not a build: two builds of one V8 version have different external reference tables, and V8 aborts on the other's blob. Name the engine build in the blob and refuse a stranger before V8 sees it - and never look for a snapshot anywhere but beside the binary.**
