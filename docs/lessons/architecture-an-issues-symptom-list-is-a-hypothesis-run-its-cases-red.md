# Architecture: An issue's symptom list is a hypothesis - run its cases red before you fix them

**Date**: 2026-12-19
**Lesson**: Before building what an issue asks for, read what the engine already does on that path and run the issue's cases as red tests. A case that passes at red is a mechanism to keep, and the real defect is where the red tests fail.

**Why**: An issue is written from a reading of one layer. Another layer the writer did not follow may already handle part of what it lists. A fix built on the issue's list then duplicates that mechanism or fights it, and leaves the actual gap open.

**What Happened**: GitHub #626 (lane bfw1) said a back/forward-cached page's dedicated worker "gets none of the handling" its window clients got: its service worker deliveries were neither held nor evicted.
- Reading the code before designing showed something else. Lane nav4b2's worker suspension parks a cached page's dedicated workers between tasks, so every delivery posted to the worker's sink already waited and ran in order at the restore. That is HTML's runnable-task rule, and Safari behaves the same for a message.
- The red run confirmed it. The claim and postMessage cases passed at red. The red tests that failed showed the real gaps:
  - The registry still counted the kept worker as "using" its registration, so a newer version waited and an unregistered registration stayed for as long as the page was cached.
  - Nothing bounded what the suspended worker held.
  - Every registration broadcast of the origin was queued for a worker that held no service worker object.
- The browsers told the same story from the other side. Chromium's source calls EvictFromBackForwardCache for a worker client, which reads like eviction. It returns early for a non-window client. Measured, Chrome 159 keeps the page, and its claim of the worker crashes the browser at the traversal back.

**Fix**:
1. List the issue's cases and, for each one, find the code path that runs today. Follow the message to where it actually waits (here: the suspended worker's event loop), not only the module the issue names.
2. Write the cases as tests and run them red. Expect some to pass, and say in the design which listed symptoms are already handled.
3. Put the fix where the red tests fail. Here that was the registry's bookkeeping (kept with the owner Window, window-only evictions, a bound, a broadcast filter), not the delivery path.
4. Keep the passing cases as characterization tests. They pin the mechanism the fix relies on.

**Takeaway**: **An issue's symptom list is a hypothesis: run its cases red first. The ones that already pass are mechanisms to keep, and the fix goes where the red tests fail.**
