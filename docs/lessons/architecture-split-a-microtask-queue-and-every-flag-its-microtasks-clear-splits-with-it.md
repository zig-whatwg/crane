# Architecture: Split a microtask queue and every flag its microtasks clear splits with it

**Date**: 2026-12-10
**Lesson**: When one engine agent's microtask queue becomes one queue per similar-origin window agent, every piece of host state whose microtask lives in that queue - a "queued" flag, a pending set, a backup queue - must become per window agent too, and the microtask must be queued in the queue of the realm the state belongs to, never "whichever context is current".

**Why**: HTML gives each similar-origin window agent an event loop and one microtask queue; Crane ran every Window realm of a Browser in one V8 isolate with one queue, so a checkpoint that a termination ended (V8 15.7 MicrotaskQueue::RunMicrotasks deletes the running queue's ring) discarded every tab's jobs (GH #162). Splitting the queue (one v8::MicrotaskQueue per window agent, Blink's WindowAgent model) fixes that - but the mutation observer state (DOM 4.3's queued flag and pending observers) and the custom element reactions state stayed one per engine agent. Then tab B's mutation found the flag set by tab A's notify, which sat in A's queue: A's queue aborted, B's observers were never notified. And `engine.queueMicrotask(agent)` put a host microtask in the CURRENT context's queue, which on a Browser's thread is the first tab's (entered for its life) whenever native code - the parser, a task with no realm entered - queues for another tab.

**What Happened**: Lane mtq1. The design moved only the queues and listed the shared bookkeeping as a "known residual"; the integrator ruled it a regression the split itself would introduce ([ruling mtq1-1]) and moved MO and CE state to a per-window-agent record (html AgentHost.WindowAgent; Blink: MutationObserverAgentData and CustomElementReactionStack are Supplement<Agent>). Moving the state showed the second gap: the queueing call named no realm, so a new operation, `engine.queueAgentMicrotask(realm, ...)`, queues in the realm's window agent's queue ([ruling mtq1-3]). Two red tests pin both (tests/html/mtq1_window_agent_state_test.zig): B's mutation while A's notify is queued, A's checkpoint aborted; and native code with A current mutating B's document.

**Fix**:
1. One V8 queue per window agent key (WindowRealmOptions.agent_cluster), every context of its realms made with it; the event loop's checkpoint runs the default queue then each window agent's; a script's clean up runs only its realm's.
2. The MO and CE state per window agent, found from the realm's key (ContextData.agent_cluster), held by its Windows, freed once idle (no queued microtask borrowing it, no definition pointing into it).
3. Agent microtasks queued by realm (`queueAgentMicrotask`), not by current context.

**Takeaway**: **When you split a queue, list every flag or set that a microtask in it clears and split it the same way, and queue that microtask by the owner's realm, never by whatever context happens to be current.**
