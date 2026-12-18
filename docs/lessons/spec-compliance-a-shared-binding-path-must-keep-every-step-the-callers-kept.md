# Spec Compliance: A shared binding path must keep every step its callers kept

**Date**: 2026-12-18
**Lesson**: When conversions move from many impls into one shared binding path, that path must be as exact as the most exact caller was. A fast path that used to be harmless in one corner of the binding now runs for everyone, and any step it skips becomes a loss everywhere.

**Why**: Before GitHub #505 each impl converted its own sequence argument with `engine.iterate`, the full iterator protocol (WebIDL 3.2.21.1). The binding's existing sequence path served only union sequence arms. That path read an Array index by index, kept the length it had at the start, and never used the array's @@iterator (`sequenceFromMethod` -> `fromV8Sequence`). That is Blink's fast path (crbug.com/715122) without Blink's length re-read. Routing every sequence argument through it was a correct design, but it inherited the shortcut.

**What Happened**: The lane's first FULL A/B turned up 5 losses on files the old impls had passed:
- FileAPI Blob-constructor's "Changes to the blobParts array should be reflected in the returned Blob (pop)" and "(unshift)", in both the window and worker variants: an element's toString shrinks the array, and the stale length read the popped slot.
- webidl/ecmascript-binding/sequence-conversion.html's three subtests with a replaced iterator (own, on Array.prototype, %ArrayIterator%.prototype.next): the index read ignored all three.

The unit tests had not caught it, because every Array in them kept its built-in iterator and its length.

**Fix**: Iterate an Array like any other iterable, through the @@iterator method that step 2 got once, with the length read at each step. That is what Gecko (ForOfIterator) and WebKit (forEachInIterable, whose fast path runs only while `isIteratorProtocolFastAndNonObservable`) do. Delete the index path. Add binding tests that replace each of the three and shrink the array during conversion. A fast path can come back only behind a check that the protocol is unobservable, such as V8's array-iterator protector exposed as an engine operation.

**Takeaway**: **Before routing many callers through one path, diff each caller's old algorithm against the shared one, step by step, and test the steps the shared one skips. A fast path is safe only while the steps it skips cannot be observed. Run the FULL A/B: it caught what the unit tests could not.**
