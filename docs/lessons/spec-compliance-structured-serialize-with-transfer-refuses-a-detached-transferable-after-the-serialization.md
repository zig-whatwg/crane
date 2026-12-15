# Spec Compliance: StructuredSerializeWithTransfer refuses a detached transferable after the serialization

**Date**: 2026-12-14
**Lesson**: HTML checks a transfer list twice - shape and duplicates before StructuredSerializeInternal (step 2), detached-ness after it (steps 5.1, 5.2) - so a getter's exception wins over a detached transferable's DataCloneError, and a buffer detached by script during the walk is refused.

**Why**: Step 2.4's note says why: "transferable is not transferred yet as transferring has side effects and StructuredSerializeInternal needs to be able to throw first". Checking everything up front looks safer and is wrong: the order of exceptions is observable, and so are bytes a getter writes into a buffer before it is transferred (step 5.4.1 copies them after the walk).

**What Happened**: transfer-errors.window.html failed 5 of 17 at main (all three browsers pass 17/17): Crane's V8 adapter refused detached ArrayBuffers and platform objects at step 2, copied each buffer's bytes before the serialization, and took "the same buffer twice" from the backing-store pointer - which every detached or zero-length buffer shares as null, so two new ArrayBuffer(0) could not be transferred together (lane blk10).

**Fix**: keep step 2 to shape and identity; after WriteValue check every buffer's detached state, then its detachability, then copy, then detach (Blink's SerializedScriptValue::TransferArrayBufferContents order); leave a platform object's detached check to its transfer steps, which run after the serialization.

**Takeaway**: **When a spec splits validation around a step that can run script, keep the split - each half's exceptions, and the state script leaves behind, are observable.**
