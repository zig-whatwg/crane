# Architecture: A download is committed whole, so its hand-off to the host is one field

**Date**: 2026-12-16
**Lesson**: Before building a path that gives a host a navigation's response body, read how the response is committed: Crane commits every non-HTML response whole, so the body is already in memory when the navigation decides it makes no document.

**Why**: HTML "load a document" hands a response it makes no Document of (a MIME type it does not display, `Content-Disposition: attachment`) to "external software" - a download. #465's `--html-markdown-negotiate` and `--html-markdown-alternate` need a text/markdown answer's body, and HTML makes no document of text/markdown, so the CLI has to be that external software. It looked like it needed a download pipeline: a host hook, a body reader, buffering on demand.

**What Happened**: Lane md1 traced the branch before asking for files. In `fetchDone` (src/webidl/impls/HTMLIFrameElement.zig) only a response that `streamsIntoDocument` - an HTML document with no Content-Disposition - goes to the parser as it arrives; every other response waits for its whole body (`ArrivingResponse`) before `respond`. So when `!responseMakesDocument` reports `ready_to_commit` with the `.download` outcome, `response.body` holds every byte, and it is freed right after. The grant asked for shrank from "the external-software branch hands the host the response" to one borrowed field: `ready_to_commit.body`, set for `.download` only ([ruling md1-11]).

**Fix**: `observer.Event.ready_to_commit` gains `body: []const u8 = ""` (BORROWED for the call, `.download` only). `reportReadyToCommit` passes `response.body` for that outcome. A host listener copies what it keeps. The page sees nothing new: no document, no event (tests/cli/md1_handoff_test.zig).

**Takeaway**: **Trace where a response's body is before designing how to deliver it: a non-HTML navigation response is already whole when its commit is decided, so the host hears it on the milestone it already listens to.**
