# Debugging: Name what a scope holds before you fix its leaks

**Date**: 2026-12-11
**Lesson**: A leak count per test hides its causes; print each leaked block's type and each live Instance by interface at the scope's end first, and a long list of leaking tests sorts itself into a few mechanisms in one run.

**Why**: A standalone scope's end logged one line per test: "N block(s) and M Instance slot(s) alive" (GH #317). The line said that a test leaked, but not what it leaked or who should have freed it. Reading 69 test files one at a time to guess the owner would have taken days, and each guess would have cost a pool run.

**What Happened**: Lane drain1 (GH #409) had to drain 214 listed tests. One Linux run with the list ignored, plus a local patch, named every leak. The patch called the heap's `leakReport` per type, and the scope's own `reportLiveInstances`, before the error line. The names split the 214 into four mechanisms:
- A fixture's storage made by hand and never given back (all 61 tests-runtime tests). This included a hand-written VTable with no `state_size`: `Instance.init` sized the block by its StateType, and `Instance.deinit` freed only the slot, so the block stayed.
- An object the test owned, ended with `interfaces.X.deinit`. That is a destructor only, so the slot and the State block stayed. This was 79 tests-dom tests and most of tests-html and tests-v8, and every one showed lifecycle flags 0b00000000.
- A document getter's collection that nothing freed.
- A leak the test makes on purpose, which should take the count (`heap_leak_count_out`) instead of being listed.

Only 2 of the 214 pointed at the product: an orphaned `<embed>` or removed `<style>` whose element-level state the final sweep never reached. Those blocks were the only ones with 0 Instance slots beside a typed InternalState.

One trap hid inside the third mechanism. A `[SameObject]` getter returns the same object on every read. A helper that recorded each returned object to free later freed `document.images` twice, and the process crashed in `onObjectFreed`.

**Fix**:
1. Print, beside the count, each leaked block's type (`LeakLine.type_name`, or its allocation site) and each live Instance's interface with its lifecycle flags.
2. Group the tests by what is left. Flags of 0 mean nothing ever tore the object down. Blocks with no slot mean a node level's own state was never freed.
3. Fix one mechanism at a time and commit each separately. Free what a test owns with `runtime.Instance.deinit`, or with `runtime.gc.onObjectFreed` for an object a cache can still find. Free each object once.

**Takeaway**: **Before you fix a leak list, make the leak name itself: the block's type, the instance's interface and its lifecycle flags. The pattern is visible in one run, and the few real product leaks stand out from the test-hygiene ones.**
