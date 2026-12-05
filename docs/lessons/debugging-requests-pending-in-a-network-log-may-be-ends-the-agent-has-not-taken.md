# Debugging: Requests "pending" in a network log may be ends the agent has not taken

**Date**: 2026-12-04
**Lesson**: Before blaming the network for requests that stay pending, put the network thread's own view beside the agent's: when each transfer ended on the network thread, and when the agent took that end. If the network thread holds nothing and the gap is seconds, the agent thread is busy, and a stack sample shows with what.

**Why**: Crane's transfers run on the Browser's network thread, but a fetch hears its response only when its agent's event loop pumps the network (`NetworkScheduler.pump`, once per turn). A DevTools-style log marks a request pending until the agent has the response. So a page whose main thread is busy shows the same symptom as a stuck connection pool: requests to one busy host stay pending, readyState stays interactive, load never fires. A busy thread looks like a network bug.

**What Happened**: GitHub #119 described nytimes.com, espn.com and reddit.com with requests to one host left `[pending]` (79 on static01.nyt.com) and load never firing, and it read like connection starvation. Lane netpend1 added a trace line for each step of each transfer (queued, slot, added to curl, curl's end, head, over, agent took head and end) and a listing of what the network thread held every 2 s. On nytimes.com the thread held 0-3 transfers at 84 of 85 listings and no transfer ever waited for a connection slot, while the agent took each end p50 0.98 s, p90 9.7 s and up to 29.8 s after the thread had finished it. One static01 image was read whole 22 ms after it was queued, and its head reached the agent 17.3 s later. A 1 s stack sample every 4 s put the agent thread in style recalculation in 34 of 35 samples, forced by page script's geometry reads (#131). espn and reddit showed the same. A local server with 300 same-host images, slow answers included, loaded in Chrome's time over HTTP/1.1 and HTTP/2, with the network-to-agent gap at 0-2 ms while the agent was free.

**Fix**:
1. Trace both sides of the hand-over with times on one clock: when the network thread ended the transfer, and when the agent took it. Their difference separates "the network is slow" from "the agent is busy".
2. List what the network thread holds at intervals: a stuck pool shows transfers waiting for slots or held in curl; a busy agent shows an empty thread.
3. Take time-resolved stack samples (macOS `sample <pid> 1` every few seconds) of the release console to see what fills the agent's thread.
4. Reproduce locally first: the load on a local server says whether the network alone can produce the symptom.

**Takeaway**: **"Pending" means the agent has not taken the response, not that the network has not delivered it. Measure the gap between the network thread's end and the agent's take before you design a network fix.**
