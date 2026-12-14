# Architecture: A cache entry whose key object died pins it until LRU reaches it

**Date**: 2026-12-13
**Lesson**: A cache that holds its key objects (so their addresses are never reused) also keeps them alive after every real holder let go; when a workload replaces those objects on every update, each update leaves one dead entry pinning one dead object, and a bytes cap on the cache's own memory does not see it. Evict entries whose key object nothing but caches hold, count the bytes a cache alone keeps alive toward its cap, and measure it on the row that replaces the key every update.

**Why**: The custom-property store (GH #426) keyed entries by the parent's custom-property record and held a reference on it (lesson architecture-a-cache-keyed-by-identity-needs-equal-objects-to-be-one-object). A script that sets a custom property on the root makes a new root record on every style update: the walk's entry was keyed by, and resulted in, the previous record - dead after the next update, and still held. Entries were ~140 bytes, so the 64 KB own-bytes cap admitted ~450 of them, each pinning a ~3 KB root record and its substituted values.

**What Happened**: The Linux shadow pair's default pass showed style.custom-shared-3000 steady 9.1 against 8.1 MB (information only); a collected memory pass confirmed it (8.2 vs 7.3 MB, one level each). A forced style read after teardown changed nothing, and a standalone page sized by elements and updates separated the terms. The fix: CustomProperties.cache_holds counts the references caches hold - the store's entries AND the matched-properties cache's kept styles, without which a record the MPC still held never looked dead - and an entry whose key parent's every reference is a cache's (or its own result's parent link) is evicted before each add and on misses. A backstop counts exactly what the store alone pins (chains and owned values) every max(32, live) operations and evicts while over the cap. The all-miss row (style.custom-unique-3000: 1,500 adds and evictions an update, none served) then needed the second-sighting admission rule (lesson architecture-a-caches-admission-rule-follows-what-its-entries-did-not-how-many-there-are): collected 8.4 -> 7.8 MB against base 7.7. One more trap: a count that is O(entries) run "on every add near the cap" ran on every miss of a cache that lives at its cap.

**Fix**:
1. For every object a cache holds to keep a key address unique, ask what releases it when its real holders are gone; an LRU cap is not that.
2. Count cache holds on the object itself (every cache that holds it), so "no real holder" is a refcount comparison.
3. Charge the cap with what the cache alone keeps alive, not only its own allocations; recount on a schedule proportional to the cache size.
4. Add a cost row where the key object changes every update, and read its collected memory, not only time and instructions.

**Takeaway**: **A cache that holds its keys to keep their addresses unique keeps dead keys alive: evict entries whose key no real holder keeps, and charge the cap with what the cache alone pins.**
