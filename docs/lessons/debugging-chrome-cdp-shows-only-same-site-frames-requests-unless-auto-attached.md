# Debugging: Chrome's CDP shows only its same-site frames' requests unless it auto-attaches to the others

**Date**: 2026-12-07
**Lesson**: Before comparing a page's request count, pending requests or slowest requests with Chrome's over CDP, attach to Chrome's cross-site frames (`Target.setAutoAttach` with `flatten: true`, then `Network.enable` on each attached session): with site isolation they are other targets, and the page's own session never hears their requests.

**Why**: Chrome puts each cross-site iframe in a renderer process of its own (an out-of-process iframe). Its network events go to that frame's target, not to the page's session. Crane runs every frame of a tab in one process and reports all of them on the page's session. A script that listens on the page's session alone therefore sees every Crane request and only Chrome's same-site ones.

**What Happened**: Lane pages2 (GitHub #119) measured eight real sites in Crane and Chrome 157 over CDP. Crane's 60-second counts were 4 to 15 times Chrome's at Chrome's load event (usatoday.com 4,067 against 268, theguardian 1,239 against 96), which looked like a duplicate-fetch or cookie-sync bug in Crane. With auto-attach on every session and the same 60 seconds, Chrome made as many requests or more (nytimes.com 1,885 against Crane's 966; usatoday 1,034 across 107 child targets). The gap was the measurement. Note also: `waitForDebuggerOnStart: true` without `Runtime.runIfWaitingForDebugger` on every new target pauses those frames, and Chrome's load event then never fires.

**Fix**:
1. On the page session: `Target.setAutoAttach {autoAttach: true, waitForDebuggerOnStart: false, flatten: true}`.
2. On each `Target.attachedToTarget`: `Network.enable` (and the same user agent override) on the child's `sessionId`, and `Target.setAutoAttach` there too for nested frames.
3. Key requests by session id and request id: request ids repeat across sessions.
4. Compare counts over the same window (here 60 s, not "until load"): Chrome reaches load before ad frames start their cookie-sync chains; a slower engine meets them before its load.

**Takeaway**: **A CDP request count from Chrome's page session is its same-site frames' count. Auto-attach to the cross-site frames before you compare it with Crane's.**
