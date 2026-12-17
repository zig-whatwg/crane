# Architecture: A field-by-field copy of a struct drops every field added after it

**Date**: 2026-12-16
**Lesson**: A hand-written copy that lists a struct's fields one by one silently drops every field the struct gains later, so take the whole struct and replace only the fields the copy must own.

**Why**: `XMLHttpRequestState.setClient` (src/xhr/internal/state_machine.zig) kept send()'s request client by building a new `RequestClient` field by field. Each time `RequestClient` gained a field, every other user got it through "populate request from client", but the XHR's copy did not. Nothing failed to compile, and nothing failed loudly. The request simply lacked what the field carried.

**What Happened**: GH #395, filed as a flake. In preload/preload-xhr.html, an XHR right after a `<link rel=preload as=fetch>` of the same URL had to be answered by the preload, giving one Resource Timing entry. Crane reported two:
- after the link's load event, 40 of 40 runs;
- immediately after inserting the link, 25 of 40 runs, and 39 of 40 with every core busy.
The timing dependence pointed at a race in when the preload enters the map of preloaded resources, but there was none: the link registers its preload synchronously at insertion. The XHR's request never reached the map at all. `setClient` had dropped `document_resources`, the route Fetch step 11 reads, and three other fields added to `RequestClient` after the copy was written:
- `has_cross_site_ancestor` (#473's same-site rule);
- the SRI violation reporter;
- the COEP violation reporter.
The "flake" was the first subtest passing only when the XHR finished before the preload reported its own timing entry.

**Fix**:
1. `setClient` copies the whole client (`var copy = client;`) and then replaces only what it owns: the strings the client lends for the call, and the cloned policy container.
2. A comptime check over `@typeInfo(RequestClient).@"struct".field_names` and `.field_types` fails the build if a slice field is not on the owned list. A whole copy carries borrowed pointers safely, but a borrowed slice that the client lends only for the call would dangle. (In the pinned toolchain `std.meta.fields` is a compile error, "deprecated in favor of @typeInfo", and `Type.Struct` has no `fields` slice: read the type info the way the codebase already does, as `vtable_builder.zig` does.)
3. The red tests pin the dropped fields: `setClient` keeps them, and `createRequest`'s request carries the document's route.
4. The fix exposed a second question that the copy had hidden: a synchronous XHR now reaches Fetch step 11. That got its own ruling (a consumer that cannot wait leaves a pending preload in the map, docs/deviations.md).
5. It was not the whole cause. With the route in place the file still failed 40 of 40: Fetch step 11 also ran after steps 12 and 14 had added headers ([the second lesson](spec-compliance-run-a-spec-steps-condition-where-the-spec-puts-it.md)).

**Takeaway**: **Never copy a struct by listing its fields: copy the whole value and overwrite what you must own, with a comptime check for the kinds of field (slices, owned pointers) that a whole copy cannot carry. A "flake" whose failure count grows with load can be a deterministic miss plus a race in what the test reads; check whether the path runs at all before timing it.**
