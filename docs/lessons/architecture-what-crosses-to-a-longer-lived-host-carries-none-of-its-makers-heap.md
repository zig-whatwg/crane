# Architecture: What crosses to a longer-lived host carries none of its maker's heap

**Date**: 2026-12-11
**Lesson**: When an object moves to an owner that outlives the Browser that made it, every byte the object reaches must move with it, or be copied into memory that lives as long as the new owner. That includes the channels it is an end of, the messages waiting in them, and the data those messages hold.

**Why**: A Browser's heap is one reservation, and the Browser's end unmaps all of it (allocator hardening). A reference count keeps an object alive, but not the heap the object lives in (architecture-a-reference-count-keeps-an-object-not-the-heap-it-lives-in.md). So a pointer from a longer-lived owner into a Browser's heap becomes a segfault the moment that Browser ends.

**What Happened**: Lane conc1 B6a-1 (GH #208) moved shared workers from their creator's Browser to the Profile, which all of that Profile's Browsers share. The worker's own memory moved first: its scope, its heap, its WorkerRegistry, and the loop that hears it end. The design covered nothing else. Then a read of port_channels.zig showed what else the worker holds of its creator: the SharedWorker's channel (`Channel.create(allocator)`), every message on it (serialized in the sender realm's allocator), any MessageChannel or stream port a page transferred to the worker, a Blob's `BlobData`, and a transferred ImageBitmap's pixels. All of them lived in the sender's Browser heap.

One test per carrier showed it. In each, the sender's Browser ends before the worker reads, and in each the worker segfaulted at the hosting commit with the port code unchanged: 5 of 5 crashed (wpt-results/lanes/conc1/evidence/b6a1-carriers-red-c44e349aa.log).

Each part of the fix bites on its own. With channels and messages moved to the Profile, but no Blob copy and no holder rehome, the Blob test and the ImageBitmap test still crashed (b6a1-carriers-bite-...log).

**Fix** ([ruling conc1-45]):
1. One chooser picks where a channel lives: `port_channels.allocatorFor(realm)`. For a Browser that shares a Profile it is the Profile's heap; otherwise it is the realm's own allocator. A Browser with no Profile stays byte for byte as before, and a test pins that.
2. Every channel maker uses the chooser: MessageChannel, MessagePort, SharedWorker, and both stream transfers.
3. A message is serialized in its channel's allocator (MessagePort's post message steps). This made port_channels' header, which already claimed so, true.
4. What a message holds of its sender's memory is copied when the channel's memory is other memory. A Blob's sidecar goes through `blob_bytes.attachmentsForProfile`, as BroadcastChannel's deliveries did since B4/B5a. An ImageBitmap or OffscreenCanvas holder goes through `TransferDataHolder.rehome`.

**Takeaway**: **Moving an object to a longer-lived owner is a survey of everything it can reach, not of what it allocates.** List each edge: channels, queued messages, attachments, transfer holders, sinks, timers, registries. Write one poison-on-free test per edge, in which the maker ends before the reader reads. Then run a bite check that removes each part of the fix in turn, to prove each one is needed. In Crane a pointer into another Browser's heap is never just a borrow.
