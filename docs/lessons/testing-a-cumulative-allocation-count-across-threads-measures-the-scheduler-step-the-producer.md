# Testing: A cumulative allocation count across threads measures the scheduler - step the producer

**Date**: 2026-12-06
**Lesson**: When a producer thread and a consumer hand buffers back and forth, the total the producer allocates over a run depends on how often the consumer got to run, not only on the design. Assert it only after the test has put the producer in step with the consumer, so the producer never gets ahead of the buffers the consumer gave back.

**Why**: The network thread reuses the body buffers its agent hands back (`Exchange.spare`), and allocates when none is waiting. While the agent's thread is held up, the server keeps filling the socket. Each perform then reads up to about 256 KiB into a buffer that grows, and the thread reads ahead into fresh buffers. When the agent finally hands back its batch, the spare list is already at its 2 MiB cap, so the batch is freed, then made and grown again on the next round. Each step stays inside the design's bound (peak live 2.5-4.7 MiB). Only the cumulative count moves, and it moves with the scheduler.

**What Happened**: tests/fetch/netthread1_thread_test.zig "... the thread's buffers go round" asserted `allocated < huge_len / 2` for a free-running 32 MiB body. It failed once in a loaded macOS gate (queue 232).
- Lane flakes10 ran a scratch copy that recorded every thread-side block by size and thread, beside main's test. The load was 2 cold builds, 2 writers syncing 128 MB files and 4 busy loops on chat2, with the launcher at utility QoS.
- Main failed 1/30 with the gate's message. The copy allocated 4.0-19.0 MiB (median 11.8 MiB; a quiet run 1.35 MiB). Blocks over 64 KiB, grown inside one perform, were a median 9.8 MiB of that. The agent's recycle freed a median 5.0 MiB past the spare cap.
- The count tracked the agent's pumps: 20-22 per transfer gave 12-14 MiB, 45-79 gave 4-7 MiB.
- Holding the agent 5 ms after each pump made an IDLE host fail too: 17.9-18.7 MiB, 3 of 3 runs. That became the red commit.

**Fix**:
1. Find what the count really depends on. Record each block's size and thread, the frees, peak live bytes and the consumer's turns. Correlate the count with the consumer's turns.
2. Reproduce the dependency without load: hold the consumer a few ms after each turn. That is the race point, and it makes the red deterministic on an idle host.
3. Put the producer in step. The test server writes only as far as the test allows (`/stepped`). The test allows the next step only once the agent has been handed every byte so far, by a pump that has returned, so the emptied buffers are back with the thread. At 64 KiB steps the scratch copy allocated 233 KiB in every run, with the agent held 20 ms after each pump as without. A copy design would still allocate the whole body and fail.
4. Run the stepped test itself under the starvation load before calling it green. Each step costs a round trip of three threads. At 64 KiB, 512 steps took 27-93 s at background QoS and ran out the test's 60 s, twice in 60 runs. 256 KiB steps on a futex-woken writer took 3.4-27 s, with 0 failures in 60 runs, and allocated 1.2-2.1 MiB. Choose the step by the starvation numbers: fewest failures first, then time.
5. File the churn the free-running stream showed as product behaviour (queue 258), so the stepped test does not hide it.

**Takeaway**: **A count summed over a run of several threads is a scheduling measure. Step the producer to the consumer before asserting it, prove that by holding the consumer at the hand-off, and size the step so the stepped test still fits its deadline under starvation.**
