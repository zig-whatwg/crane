# Engine: A V8 termination outlives its script unless the host withdraws it

**Date**: 2026-12-05
**Lesson**: Isolate::TerminateExecution is not scoped to the script it was aimed at. It is delivered at the NEXT stack check, it survives the call that caught it when that call is not at V8 call depth zero, and a microtask checkpoint run while it is pending deletes the whole microtask queue. A host that aborts one script must withdraw the termination itself, with CancelTerminateExecution, at the moment that script is over. In Crane that moment is the outermost clean up after running script (before its checkpoint), the end of an inspector dispatch, or the end of the checkpoint it was made in. V8's call-completed callback is not that moment.

**Why**: V8's inspector ends Runtime.terminateExecution at the first call-completed or microtasks-completed callback (src/inspector/v8-debugger.cc). That works in Blink because Blink's outermost calls reach call depth zero. Crane runs every script in v8_RunWithMicrotasksSuppressed and every inspector message in NativeStepScope. Both are an Isolate::SuppressMicrotaskExecutionScope, which raises the call depth itself (api.cc), so the callback never fires for them. A TryCatch inside such a scope rethrows a termination instead of ending it (`HasTerminated() && !CallDepthIsZero()`). And V8 runs the interrupts queued while it runs them (InvokeApiInterruptCallbacks pops until the queue is empty), so an interrupt callback that asks for itself again never returns to the script.

**What Happened**: Lane cdpworker1 (GH #130). The hung-tab abort passed its tests. A bench then crashed the Browser thread about 1 run in 6 (the LoAF style-and-layout assert in updateTheRendering), only with the tip binary.
- Reading V8 9a99ed35076 for the cause showed two things. An abort asked at a script's last stack check ended the next script, another tab's (red: hung tab 9, script_interrupt_test). Every terminated script's own clean-up checkpoint ran with the termination pending and discarded every tab's promise jobs and Crane's native microtasks (a mutation observer's flag stays set for good).
- The first fix used the call-completed callback, as V8's inspector does. The tests stayed red: the suppression scope kept call depth above zero.
- The deferral for microtasks first re-requested the interrupt from inside its own callback. The script spun in InvokeApiInterruptCallbacks until the 1 s bound expired, then aborted the checkpoint anyway (hung tab 10, with a control round that showed the setup was sound).

**Fix**:
1. engine.abortInterruptedScript records what ends the abort (`.call` or `.checkpoint`). protocol_scripts.cleanUpAfterRunningScript withdraws a `.call` abort at the outermost clean-up, before its checkpoint, and so does the end of an inspector or console dispatch. Call-completed remains the backup.
2. Inside a checkpoint (engine.interruptedInMicrotask), the abort waits up to a 1 s bound ([ruling cdpworker1-27]). The requester renews the interrupt from its own thread (Server.watchAbort, every 50 ms), never from inside the callback.
3. The adapter marks the native microtasks a terminated checkpoint discarded (onMicrotasksCompleted, which every agent registers) and queues them again in order.

**Takeaway**: **Treat an engine termination as process-wide state you must clear yourself: find the point where the aimed-at script is truly over in YOUR embedding (not the engine's call depth), clear it there, before any checkpoint, and test the next script of another realm.**
