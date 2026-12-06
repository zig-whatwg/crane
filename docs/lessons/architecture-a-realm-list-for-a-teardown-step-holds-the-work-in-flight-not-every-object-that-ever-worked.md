# Architecture: A realm list for a teardown step holds the work in flight, not every object that ever worked

**Date**: 2026-12-06
**Lesson**: When a type joins a realm object list so that a teardown step can reach it (`ContextData.addObject`), it leaves the list when its work ends, not at its own teardown. The step needs only the work in flight. `forgetObject` is a linear scan, so a list that keeps every object until the collector frees it costs O(n) for each teardown. That is quadratic in the objects a page makes between collections.

**Why**: Realm object lists (src/runtime/context.zig, `RealmObjectKind`) are plain arrays: `addObject` appends, and `forgetObject` scans for the entry and swap-removes it. That is cheap while the list is short, and it stays short when an entry lives only as long as its work. A wrapped object's teardown, however, runs when the collector takes it, often thousands of objects after it last did anything. If the object joins at its first use and leaves in `deinitOwn`, the list grows with every object the collector has not reached yet, and each teardown scans it.

**What Happened**: Lane keepaudit1 (queue 245) ended a FileReader's read at its global's teardown, the way Blink's ContextDestroyed and WebKit's stop() do. To find the readers, it listed each one on `.file_reader_reads` from its first read until `deinitOwn`. The behaviour was right: every test, gate, probe and leak check passed. The whole-suite cost pair, however, read blob.filereader-memory instructions at 1.145, with every tip launch above every base launch (3710 M against 3240 M), while time stayed at 0.991. That workload makes about 2000 readers per run, and each one reads once. A test written for the fix found three readers still listed after their reads had ended, while script still held the readers ("expected 0, found 3").

**Fix**: A reader is listed while a read is in flight, and only then (src/webidl/impls/FileReader.zig, 55de771cd):
1. The read method lists it before the read starts. A read that fails to start unlists it again (an `errdefer` on `operation == null`).
2. Every end of a read calls one helper, `readEnded`, which clears `operation` and unlists the reader. The ends are: finish, failRead, abort(), a dropped task (onDropped), runStep's failure to enter the realm, and a read that never started.
3. The teardown step (`endReadsIn`) ends each listed read and empties the list once. `deinitOwn` still forgets a reader torn down mid-read.

The blob.html re-run measured instructions at 1.012 (within the bar). Most of the other lists already hold only work in flight: fetch calls, XHR fetches, classic script fetches, style-sheet loads and icon loads. Four do not, and have the same shape: message_ports (every port, from creation to its end), web_sockets (every socket not yet freed), and the two worker lists. A page that churns many of those objects pays the same quadratic scan, so each needs its own measurement.

**Takeaway**: **List an object for the teardown step only while it has work for that step to end. An entry kept until the collector frees the object turns a linear `forgetObject` into a quadratic cost, which a correctness gate never sees and only an instruction count catches.**
