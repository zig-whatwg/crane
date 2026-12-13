# Architecture: A reader that sorts its output hides producers that break the order

**Date**: 2026-12-13
**Lesson**: When a reader that re-sorts its output is replaced by one that relies on the stored order (a merge, a binary search), first assert the order where the data is made: a producer that broke the documented order passed unseen while the reader sorted, and fails only after the change, far from its cause.

**Why**: `CustomProperties.create` documents its changes as "sorted by name, unique", and `find` binary-searches the entries on that basis. `names()` collected the chain's names and sorted them, so it gave the right list for a record whose entries were out of order. Nothing checked the order where records are made.

**What Happened**: Lane gcs424 (GH #424) made `names()` one merge of the chain's sorted entry lists, which is O(names x records) where the old search-and-sort was O(n^2). The Linux gate then failed `vars1_custom_record_test`'s "names: valid values only, overridden once, in code-point order": its root record was made from changes added as `--b, --gone, --Z`, out of code-unit order (`--Z` sorts first). On that record `find('--Z')` was already wrong. The cascade passes sorted changes (cascade.zig, "one per custom property name with candidates, sorted by name"), so production was right, and the test held a state no caller makes. The fix ([ruling gcs424-1]) put the test's changes in order and added a Debug-only check in `create` that its changes are sorted and unique.

**Fix**:
1. Before relying on a stored order, grep every producer of the structure (here `CustomProperties.create`'s callers, tests included).
2. Add the order check where the structure is made, Debug-only when the producer is on a hot path (`if (comptime builtin.mode == .debug)`), so a broken caller fails at its call site.
3. A test that fails after the change is first read as "which side broke the contract": fix the test's input when it violates the documented precondition, not the reader.

**Takeaway**: **A sort in a reader is a silent repair of every producer: assert the order where the data is made before you remove it.**
