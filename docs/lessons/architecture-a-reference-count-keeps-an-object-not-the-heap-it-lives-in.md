# Architecture: A reference count keeps an object, not the heap it lives in

**Date**: 2026-12-09
**Lesson**: A refcounted record that another Browser can hold must be made in memory that outlives every holder (the Profile's), because a Browser's end frees its whole heap whatever the record's count says.

**Why**: Each Browser has its own heap. When the Browser ends, that heap is released, and every allocation in it goes with it. An atomic reference count only decides when `deinit` runs. It does not keep the allocator alive. A `file.BlobData`, a `FileBacking` or a `SerializedAttachments` made with a Browser's realm allocator is safe to share between that Browser's threads. It stops being safe the moment another Browser can hold it.

**What Happened**: Lane conc1 B4 moved the BroadcastChannel registry to the Profile and made each delivery in the Profile's allocator. The message's attachments sidecar was still the sender's. That sidecar held the sender's `BlobData` for a file-backed or composite Blob, and the `FileBacking` behind it held the sender's `BrowserPlatform` token. If the sender's Browser ended before the receiver ran the delivery, or before it read the Blob, every one of those pointers was freed memory.

The test B4 wrote for this used an in-memory Blob. An in-memory Blob is copied inline into the serialized bytes, so the test never reached the gap and would have passed with the bug present. The red that does bite (tests/html/conc1_profile_blobs_test.zig) uses a chosen file, and a composite Blob made from it. It holds the receiver's thread at a gate while the sender posts and ends.

**Fix** (B5a):
1. Register what can cross with the shared owner when it is made. A file a Profile's page chooses gets its token in the Profile's store platform, and its source in the Profile's memory (`html.file_selection`). This is Chromium's order: `BlobRegistryImpl::Register` puts file items into the browser context's `BlobStorageContext` when the File is created.
2. Copy the small descriptor at the boundary: `file.BlobData.copyForRegistry`, called by `dom.blob_bytes.attachmentsForProfile` and by the shared `file.BlobURLStore`. The copy shares the file backing, which is already the Profile's, and an invariant checks that it is.
3. Write the red so it takes the path by reference. Check that the payload really travels by reference (a sidecar or attachment), not by inline bytes.

**Takeaway**: **A shared registry's entries, and everything they point to, must be the registry's memory. A refcount says when an object goes, never whose heap frees it.** When you move a registry to a longer-lived owner, list every pointer its entries carry and ask whose allocator made each one.
