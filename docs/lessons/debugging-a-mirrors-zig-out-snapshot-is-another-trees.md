# Debugging: A mirror's zig-out snapshot can be another tree's

**Date**: 2026-12-03
**Status** (2026-12-08, lane snap1, GitHub #211): the snapshot is built into every program - both WPT runners, the console, gc_bench, the CLI - and into libcrane.a, so a binary frozen, copied or moved alone carries its own and reads no snapshot file at all; `perf_bench check` refuses a Crane console whose launch says it started without its snapshot. What is below is the history of the file this replaced.
**Lesson**: A test Browser started without a snapshot path loads `zig-out/bin/crane_snapshot.bin` from the directory it runs in. On a warm pool mirror, that file is whatever tree last built a runner or console there, so a test can run one tree's code against another tree's snapshot. Before you take a result from a reused mirror as evidence about a tree, make sure every runtime-read artifact came from that tree.

**Why**: `src/browser/process.zig` `DEFAULT_SNAPSHOT_PATHS` puts `zig-out/bin/crane_snapshot.bin` first. The loader's stamp (`snapshot_loader.zig`, `CRANESN2`) refuses a blob only when the V8 build id or the external-reference count differs. A Window's interface objects are lazy data properties whose data is an index into `interface_bindings.constructs` (`global_constructor_handler.lazyConstructGetter` -> `makeConstruct(index)`). Any change to the interface list or its exposure shifts those indices without changing the callback count, so a foreign snapshot is accepted, and every global after the first changed entry builds the wrong interface. GitHub #105 tracks putting the constructs table in the stamp.

**What Happened**: Lane exposure1 removed about 200 interface objects from the globals. Its macOS gate on the warm slot mirror w4-m failed `cdpd1_dom_editing_test` ("an edit is seen by the page's mutation observers"). A "base" run of the same test at main on the same mirror failed too, and the lane reported it to the integrator as a main bug. Lane svgtyped1 then found main passing on clean mirrors, 12 of 12 every time. w4-m's `zig-out/bin/crane_snapshot.bin` had been built by the lane's own tip, so the main run was restored from the lane's snapshot. The tip's earlier failure had the reverse problem: the previous lane's snapshot. (The tip also failed on a fresh mirror, a separate, real defect.)

**Fix**:
1. On a reused mirror, build the artifacts a test reads at run time in the same job, before the test (af-common, 2026-12-03: `zig build wpt-runner` before `zig build test`). Or run on a fresh mirror.
2. When a "base" run fails like the tip, check the mirror's `zig-out/` timestamps against the job's start before you call it a main bug.
3. Run comparisons between two trees on two mirrors, or rebuild zig-out between them.

**Takeaway**: **A warm mirror's zig-out belongs to whoever built last: a test that loads files from it at run time is testing that tree, not yours.**
