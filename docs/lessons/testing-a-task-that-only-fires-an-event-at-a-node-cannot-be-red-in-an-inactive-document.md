# Testing: A task that only fires an event at a node cannot be red in a document that is not fully active

**Date**: 2026-12-04
**Lesson**: To prove that a task for a node of an inactive document is dropped, a listener on the node is no witness: DOM's inner invoke already skips every listener when the node document's global is not fully active. Pick a red whose effect is a callback, a promise or a state change.

**Why**: DOM inner invoke steps 2.6-2.8 (whatwg/dom#1084; Crane's EventTarget.globalsFullyActive) say: "If targetGlobal or listenerGlobal is a Window object whose associated Document is not fully active, then continue". targetGlobal is the current target's node document's relevant global. So when a node's document is not fully active (a removed frame's, say), an element task that only fires an event at that node reaches no listener. That holds whether the task runs or is dropped.

**What Happened**: Lane queuetask1's batch 2 moved element tasks to the relevant global of the element's node document ([ruling queuetask1-3]). Its planned reds were details and select events at elements adopted into a frame that is then removed. They passed at main, even with the page keeping the element alive, because dispatch skipped the listeners. The real reds were canvas.toBlob, a callback rather than an event. A second probe of the promise-settling element tasks found the cases where the choice IS observable: requestFullscreen()'s rejection (Firefox and Safari run it, Chrome drops it) and scroll promises (Chrome, the one shipper, resolves them). Those payloads had to stay on the element's own realm.

**Fix**: Keep the event-only cases as guards, with the dispatch rule cited. Find each task whose effect is not only an event, and pin its answer to the browsers': a callback, a promise, or state a getter reads.

**Takeaway**: **Before writing a red for "this task is dropped in an inactive document", check what the task does besides firing an event: listeners of an inactive document's nodes never run, so only a callback, a promise or a state change can show the difference.**
