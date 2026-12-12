# Workflow: A binary identity check needs a same-commit control

**Date**: 2026-12-11
**Lesson**: Two builds of the same commit do not produce the same bytes, so a sha256 that differs between base and tip proves nothing alone. Build the tip twice in the same mirror on the same host. The binaries are unchanged when every byte where base differs from tip also varies between the two tip builds.

**Why**: On macOS a Zig release build records build metadata in four places, and each varies from one build to the next:
- LC_UUID: 16 bytes near the start of the file.
- The n_value of each N_OSO debug-map stab: the object file's mtime, as a Unix time.
- The N_OSO object path: the build cache directory ".../o/<32 hex digits>/<name>_zcu.o", whose hash differs from one build to the next.
- The ad-hoc code signature: the page hashes of every page those three fields touch, and the CDHash.

In bufpool1's builds, the second build of the tip in the same mirror did not reuse the first. It got a new cache directory and new mtimes, so its sha256 differed too. Why it missed the cache was not investigated. A same-sized binary with a different hash is the expected result for an unchanged program.

**What Happened**: Lane bufpool1 (GH #407) removed an encoding file that nothing called. merge_gate mapped src/encoding/** to a 6,718-file targeted A/B and a 21-workload cost pair. The integrator offered to waive both if wpt_runner and the release console built at the merge base and at the tip had the same sha256 on one host. All four builds ran in one lane-named mirror on chat.local. Both pairs had the same size and different hashes: 179 bytes differed in each. The tip's wpt_runner had also been built once earlier, by the gate job, and that build differed from the identity build in the same 179 offsets. `cmp -l` placed every differing byte in LC_UUID, the N_OSO mtimes in the symbol table, the cache path in the string table, or the code signature (LC_CODE_SIGNATURE's dataoff to the end of the file). Only one base-vs-tip offset did not vary in the tip-vs-tip control: a hex digit of the cache path where the two tip builds agreed by chance. The integrator waived the A/B and the cost pair on that evidence ([ruling bufpool1-2]).

**Fix**:
1. Build base and tip in ONE mirror on ONE host, so source paths and the cache root are the same. Build the tip twice. A gate job's build and a later identity job's build serve, provided their sha256 values differ (the second did not reuse the first). If they match, the control shows nothing: build again after a clean of that artifact.
2. Compare sizes, then the offsets: `cmp -l base tip | awk '{print $1}'` and the same for tip and tip-again. Base-vs-tip offsets that are not in the control (`comm -23` of the two sorted lists) must be empty, or only characters inside a varying hex string.
3. Name each differing range with `otool -l`: LC_UUID, the LC_SYMTAB symoff..symoff+16*nsyms (N_OSO entries are type 0x66), the string table, and LC_CODE_SIGNATURE's dataoff to the end. A byte outside those ranges is a real change, so run the A/B and the cost pair.
4. Read the artifacts from the mirror's Zig cache (`~/crane-caches/<mirror>/o/*/<name>`): zig-out holds only the last build.

**Takeaway**: **A binary identity check needs a same-commit control: LC_UUID, the N_OSO mtimes, the build-cache path and the code signature vary per build. Compare base-vs-tip offsets with tip-vs-tip offsets, never only the sha256.**
