# Debugging: A flake one engine shows may be the page's own race, which that engine's speed reaches

**Date**: 2026-12-17
**Lesson**: Before blaming the engine for a nondeterministic DOM, log in the page how far apart the inputs that matter arrived, in that engine and in the reference browser: a faster engine reaches races in the page's own code that the reference never does.

**Why**: GitHub #575: the geometry harness's TodoMVC "three todos" case sometimes ended with two todos in Crane (Preact: 3 of 31 runs, 5 of 30), never in Chrome. The Preact app re-renders by `setUpdatedAt(Date.now())` after each add, and Preact's useState skips a re-render when the value is unchanged - so two Enters whose handlers run in the same millisecond leave the last todo in the model and out of the DOM. The harness sends keyUp, Input.insertText and the next Enter back to back; Crane answered the three CDP round trips in 0.25-2.4 ms, Chrome 160 in 0.8-1.6 ms. Every failing run had the two Enters' Date.now() equal (performance.now() 0.25-0.5 ms apart) and the list length stuck at 2 after the third Enter's microtasks.

**What Happened**: The same case's AngularDart flake looked alike and was not: there the per-event log showed Chrome firing `change` on Enter before `submit` (the app's ng-model reads it) and Crane firing none - an engine defect (#516). One instrumentation pass - capture and bubble listeners at the window for keydown, keypress, beforeinput, input, change, submit, with Date.now(), performance.now(), the field's value and the list length, plus a microtask after each - separated the two causes in an hour, in both engines.

**Fix**:
1. Count the red first (N runs, failures), quiet and under load.
2. Install the event log in the page (Runtime.evaluate after the load settles), run both engines, and read the gaps between the inputs and what the page saw at each step.
3. If the reference browser shows the same events in the same order and only the timing differs, the race is the page's: pace the driver as a person does (wait for the page to settle after each commit) instead of changing the engine. If the order or the events differ, it is the engine's: fix it with a test that pins the order.

**Takeaway**: **A faster engine is not a flaky engine: log the page's own view of the inputs in both browsers before deciding whose race it is.**
