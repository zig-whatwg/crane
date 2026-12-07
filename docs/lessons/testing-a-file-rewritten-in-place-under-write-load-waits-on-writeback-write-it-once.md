# Testing: A file rewritten in place under write load waits on writeback - write it once

**Date**: 2026-12-07
**Lesson**: A step that writes thousands of files and then rewrites them in place (truncate and write again) is fast on a quiet host and stalls on a loaded one. Each in-place rewrite waits in the kernel's writeback throttling while the disk is busy with other writers. Produce each file's final bytes in memory and write it once.

**Why**: On Linux, a file that is truncated and written again is flushed when it is closed (ext4's documented auto_da_alloc). That flush is block I/O from the writing process itself, and the block layer's writeback throttling holds it whenever builds or fsync writers keep the disk busy. A new file's write stays in the page cache. So the cost of a rewrite pass grows with other processes' writes, not with the work it does, and no test time bound is safe for it on a shared pool host.

**What Happened**: tests-codegen's from-scratch run (merged_model_test, queue 257) timed out at the launcher's 300 s in net2's Linux gate. The whole suite had used only 59.9 s of CPU, and its output stopped at "Stage 5: Formatting generated files". Codegen wrote every generated file raw in Stages 3-4, then Stage 5 read the tree back and rewrote about 2,950 of the files, formatted, in place. Lane flakes11 measured it on server1 with scratch stage timestamps and /proc wchan sampling:
- Quiet, the test took 5.0 s, 2.9 s of it in Stage 5.
- Under 2 cold builds, 3 fsync writers and 32 busy loops it took 46-106 s, and Stage 5 was 40-99 s of that. Stages 3-4's 2,950 new files took only 3.8-4.9 s.
- Inside Stage 5 the time followed the number of rewrites: interfaces/ (1,269 rewrites) took 27.8-66.4 s, callbacks/ (0 rewrites) 43-61 ms.
- The process was in `D rq_qos_wait` in 60-70% of samples.
- The testing allocator was not the cost: the same run on the churn allocator was as slow.

**Fix**:
1. Place the time per stage, quiet and under write load, and sample the process's wait channel. `D rq_qos_wait` or `balance_dirty_pages` means the writes, not the CPU.
2. Count what each part rewrites. A part whose time follows its rewrites under load is the cause.
3. Produce the final bytes in memory and write each file once. Codegen's writers now write into `format.GeneratedFile` (an allocating writer), whose `finish` formats the text and writes the file; the rewrite pass is gone. The devtools protocol generator already worked this way.
4. Keep the output byte-identical: codegen-check compares a from-scratch regeneration with the committed tree.

**Takeaway**: **Never write a file and then rewrite it in place: under a pool host's write load every in-place rewrite waits on writeback. Build the final bytes in memory and write once.**
