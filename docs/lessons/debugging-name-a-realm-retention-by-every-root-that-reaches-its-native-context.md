# Debugging: Name a realm retention by every root that reaches its native context, after a trailer file

**Date**: 2026-11-27
**Lesson**: To find what keeps a realm alive, take a V8 heap snapshot after a second, trivial file has run (`CRANE_HEAP_SNAPSHOT=<path>` on the WPT runner writes one at each file's journal record), then list, for each `system / NativeContext` node, EVERY GC root that reaches it over strong edges, with its path. A single shortest retaining path misleads.

**Why**: Two traps in a V8 snapshot's graph:
- Ephemeron tables add synthetic edges from a key to its value ("part of key (X) -> value (Y) pair in ..."). A breadth-first search over them finds a "path" through a table that only the context itself reaches. Skip those edges. The name has a second form, with the table slot's index in front ("323 / part of key (system / FunctionTemplateInfo @...) -> ..."), so test that the name CONTAINS "part of key", never that it starts with it. A starts-with filter let those edges through, and lane hleakoac1's first walk named FunctionTemplateInfo entries in a native context's slow_template_instantiations_cache as the retainers of leaked contexts (2026-11-28).
- The shortest path from the root is often a detour (through a global proxy's map's constructor, or a long-lived intrinsic), and it hides the root that actually forms the cycle.
A snapshot taken at the leaking file's own record still shows its page alive; the trailer's record is the first at which only retained realms remain.

**What Happened**: Lane rc10's first BFS script named a FunctionTemplateInfo's ephemeron entry as the retainer of a leaked context. With ephemeron edges skipped and every `(Global handles)` child searched separately (tmp/rc10/heapsnap2.py in the lane's worktree while it lasted), the five baselined files gave exact answers in one run each: SourceTextModule records (four files), a stream's stored Error and a rejected [[closedPromise]] (one), a BYOB view, its pull-into buffer and a module (one). A filter that hid "Promise [object]" roots of three hops or fewer hid one of those answers until it was removed.

**Fix**: For each leaked context, print the roots that reach it (root group, the root node's name and type, the path's hops). Run the leaking file then a trivial crashtest in one runner, so the snapshot is the trailer's. Do not filter roots by name.

**Takeaway**: **A heap snapshot answers "what keeps this realm" exactly when you ask every root, skip ephemeron key-to-value edges, and read it after a trailer file - not from one shortest path.**
