# Spec Compliance: A browser keeps a handle in-process and can drop it at a wire boundary

**Date**: 2026-12-03
**Lesson**: Before writing "browser X keeps a Blob in this serialized value", follow the value to every place where the browser rebuilds it from bytes: a handle the serializer kept in memory can be dropped there, and only there.

**Why**: Every engine's structured serializer keeps a file-backed Blob as a handle beside the bytes - Blink's SerializedScriptValue holds BlobDataHandles, Gecko's StructuredCloneHolder BlobImpls, WebKit's SerializedScriptValue blob handles. What reaches script later depends on whether the feature keeps that object or only its wire bytes. A source read that stops at the serializer predicts "kept" for all three, and is wrong for some features in some browsers.

**What Happened**: Lane blobsync1 (GH #28) moved history state, navigation API state, Notification data and User Timing's detail onto the attachments sidecar. The serializers agreed; the boundaries did not:
- **History.** Chrome keeps the SerializedScriptValue in its HistoryItem, so the same document reads a lazy Blob. `HistoryItem::Create(PageState)` rebuilds a restored entry from wire bytes only, and `V8ScriptValueDeserializer::GetBlobDataHandle` then fails. So after a cross-document traversal history.state is null; `V8ScriptValueSerializer::AttachBlob` says this path "never succeeded with blobs". Gecko's `StructuredCloneData::WriteIPCParams` sends the BlobImpls with the state. WebKit's `FrameState.sessionStateObject` carries the whole SerializedScriptValue. Ruling blobsync1-1: keep the Blob.
- **Notification data.** Chrome stores `GetWireData()` only, so data is null for any Blob. Gecko base64-encodes the data, and `GetDataAsBase64` fails with cloned DOM objects, so the constructor throws. WebKit keeps the SerializedScriptValue, so the Blob survives. That is a three-way split, decided by mechanism (ruling blobsync1-2).
- **User Timing.** All three keep the serialized object on the entry: no boundary.

**Fix**:
1. For each feature, find where the browser stores the serialized value: the object itself, or `GetWireData()` / `ToWireString()` / base64 / an IPC message.
2. At each wire boundary, check whether the handles go with it (IPC attachment arrays) or not (PageState, wire bytes).
3. Write down the outcome for each case separately: same document, after a cross-document traversal, from a stored copy. A browser can split by case.
4. Cite the boundary function, not only the serializer, in the golden-rule-2 comment.

**Takeaway**: **A serializer that keeps a handle proves nothing about the feature: read where the feature turns the value into bytes, because that is where a browser drops what it kept.**
