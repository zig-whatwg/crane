# Architecture: A shared sequence's barrier must wait only for its own store's writes

**Date**: 2026-12-05
**Lesson**: Several stores share one write sequence, and a read must see its own store's earlier writes. If that read's barrier waits for every job on the sequence, it also waits behind other stores' commits. Each of those can be seconds of fsync under write load. Count jobs per store, and make the barrier wait only for its own store's jobs posted before it. The sequence still runs every job in the order posted.

**Why**:
- A Browser with a profile directory writes all of its stores on one thread, the storage sequence (src/storage/sequence.zig): localStorage, cookies, the HTTP cache, IndexedDB and Cache Storage.
- `barrier()` waited until `finished >= posted` over all jobs. localStorage's first read of an area called it so that the area's own last batch would be written first.
- Chrome keeps the stores apart. A localStorage area loads on DOM storage's own database sequence (async_dom_storage_database.cc, RunTaskOnDbSequenceAndRecordHistograms), and Cache Storage schedules its own operations (cache_storage_scheduler.h). So in Chrome an area's load never waits for a Cache Storage write.

**What Happened**:
- tab1_capi_profile_test's first `localStorage.setItem` through the C ABI timed out at crane_tab_evaluate's 30 s bound (queue 195). It failed 1/10 and 2/30 under two concurrent cold builds plus three fsync writers on server1, and 0/10 under the writers alone.
- Lane flakes9 added scratch timestamps around the evaluation, the barrier, the read and every sequence job, and mapped the job's run pointer with `nm`. The first read had waited 11.6 and 13.2 s at the barrier for one pending job: `cache.store.Storage.PurgeJob.run`.
- That job is Cache Storage's purge of an earlier Browser's doomed caches, run at every profile Browser's start. On a fresh profile it created the cache_storage store (a file, its WAL and its table, each synced) only to find nothing to purge.
- The read's own store creation took another 18.8-20.7 s, so the total was about 32 s against a 30 s bound.

**Fix**:
1. Each `Job` carries the store it writes (`sequence.Store`). The sequence counts posted and finished jobs per store, and `barrierFor(.local_storage)` waits only for localStorage's own jobs posted before it. The order stays exact, because jobs run in posting order, so the store's last job finishing means all of its earlier ones have.
2. Do no start-up work that writes nothing useful. The purge opens its store with `create = false` and returns on NotFound. Chrome purges when the index loads, at the first Cache Storage operation (legacy_cache_storage.cc SimpleCacheLoader::LoadIndex), not at browser start.
3. Pin both behaviours:
   - with another store's job holding the sequence, an area's first read returns at once (red at main: it waited);
   - a same-store commit posted before another reader's first read is still waited for, and read back;
   - a fresh profile's start makes no Cache Storage store.

**Takeaway**: **A barrier on a shared sequence is a wait on every store's disk. Give each job its store and let a read wait only for its own - and to find which job held it, timestamp every job and `nm` the run pointer.**
