# Architecture: A thread hand-off moves the buffer, not the bytes

**Date**: 2026-12-01
**Lesson**: When work moves to another thread, hand the data across by moving its buffer and giving the emptied buffer back. Do not copy the bytes into a staging buffer on one side and copy them out again on the other.

**Why**: A single-threaded design copies a body once, from where curl wrote it straight to its consumer. Splitting it across two threads tempts a "safe" design: copy into a shared staging buffer under a lock, then copy out into a private piece before the callback. Each of those copies is a full pass over the body. A staging buffer that grows as the body arrives also reallocates and copies again on every growth, and on a hardened heap a large block allocated from the non-owner thread takes the shared, locked path and recommits pages.

**What Happened**: Lane netthread1 moved every transfer to the Browser's network thread. The first build was 2.4x faster on fetch.loopback-stream (4 MiB bodies read through a reader), but the cost pair read 1.292 on instructions (costpair-b14b57373). Per byte, the tip used 1.43x the base's instructions and 1.4 cores. Running `sample` on the release consoles, per thread, with the workload looped for 6 s:
- The network thread spent most of its non-socket time in `ArrayList.ensureTotalCapacityPrecise`: growth copies plus `BrowserHeap.recommit` madvise.
- The agent spent its time in the `dupe` of each 64 KiB piece, whose allocation also madvised, before its client copied the piece a third time.
- Nothing spun: an idle Browser's thread takes 0 turns.

**Fix**: The approach is Chromium's mojo data pipe, which the network service writes into and the renderer reads straight out of (URLLoader::ReadMore, ResponseBodyLoader):
- `Transfer.takeBody(replacement)` hands the exchange the buffer curl's writes filled and gives the transfer a recycled one.
- The agent hands its client slices of that buffer, with no copy. The buffer lives on the exchange, which the pump holds across the callback, so a callback that cancels its job cannot free a piece it is reading.
- Emptied buffers go back to the thread (`Exchange.spare`, at most 2 MiB of capacity), and only from the outermost pump, because a nested wait may still be reading a piece.
- The workload's own loop, minus a control page, went from 820 M instructions (base 564 M) to 576-675 M (base 633-678 M). Wall time stayed at 37-51 ms against 93-98 ms.
- The red test counts allocations: a 32 MiB body cost the agent 525 blocks, and now costs it none.
- Two follow-ups mattered. First, give a buffer back as soon as the callback that read its last piece has returned, not when a whole take has been handed on. Otherwise the thread finds no spare, grows new buffers from empty, and on macOS the thread's allocations reached half the body (be6cf4db0). Second, size a new buffer by what the last read brought. A fixed 64 KiB block for every small response read fetch.loopback-small 1.065 instead of 1.044 (572fec4f9).

**Takeaway**: **Across a thread boundary, move ownership of the buffer and recycle it. A body crossing threads should cost the same copies it cost on one thread. Every staging copy and every grow-as-it-comes buffer is a full extra pass that shows up as instructions even when wall time improves.**
