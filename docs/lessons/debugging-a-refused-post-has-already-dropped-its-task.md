# Debugging: A refused post has already dropped its task - an errdefer that frees it again is a double free

**Date**: 2026-12-13
**Lesson**: `BrowserHost.post` and its session-message variants run the task's `drop` themselves when they refuse it (the Browser has ended), so a caller that also frees the task in an `errdefer` - or answers its reply again - frees and answers twice, but only on the path where the Browser is gone.

**Why**: The host's contract is "exactly one of `run` and `drop` runs; false when the Browser has ended (`drop` already ran)". A post wrapper written as `create; errdefer destroy; fill; if (!post(...)) return error.BrowserGone;` reads like ordinary error handling, but the `return error` fires the `errdefer` after `drop` has freed the task (and released the side it holds). The path is cold for as long as a Browser ends only at `stop()`, after every poster has let go; a Browser that crashes (GH #418) ends while the devtools thread still posts to it.

**What Happened**: Lane crash420's red (GH #420): Target.createTarget in a context limited to one renderer whose renderer had crashed crashed the test process - `panic: double free` in `CreateTabTask.post` (browser_target.zig). A survey of every `return error.BrowserGone` in src/devtools found the same shape in `MessageTask.post` and `postUrgent` (a page session's message posted while its Browser has crashed and the devtools thread has not heard it yet) and in `WindowTask.post` (Browser.getWindowForTarget on a crashed tab: its `drop` answers "Browser window not found", then the dispatcher answered the BrowserGone error too, then the errdefer freed the task again).

**Fix**:
1. Make the task's fields (copies included) before the post, with an `errdefer` only around those allocations (`MessageTask.make`); after the post, undo nothing: a refused post returns `error.BrowserGone` with the task already gone.
2. Where `drop` answers the client itself (`WindowTask`), ignore the post's result: one answer per command.
3. Pin the path with a test where the Browser has ended before the post (a crashed renderer's tab, tests/devtools/crash420_reload_after_crash_test.zig).

**Takeaway**: **When a post's refusal runs the task's drop, the poster owns nothing after the call: no errdefer past it, no second answer. Survey every wrapper of that post when an object gains a way to end on its own.**
