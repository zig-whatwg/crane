# Architecture: An engine record that script can still reach outlives the host object it was made for

**Date**: 2026-11-30
**Lesson**: The host freed its module scripts with their document's module map. ModuleScript.destroy also released the adapter's Module Record. A page that still held a function from a navigated-away frame's module then read import.meta.url as undefined, and that import.meta had no resolve().

**Why**: In HTML, a module script is its Module Record's [[HostDefined]], so it lives as long as the record. HostGetImportMetaProperties reads the script's base URL whenever import.meta is first touched, whether or not its document still exists. V8 keeps the module alive as long as script reaches it, because a function defined in the module holds its context. Crane's host owns its scripts per document, and it releases the engine's handle along with them. The engine then has no record for a module that V8 still runs code from.

**What Happened**: Lane smallrt1 (queue 35) probed the browsers. After the frame is removed or navigated away, Firefox 161 and Safari 27 answer the module's URL. Chrome 157 makes an empty import.meta, because Blink's HostGetImportMetaProperties returns early once its Modulator is gone.

Crane's results depended on timing:
- A removed frame whose document lived on in its detached realm answered correctly.
- A navigated-away document's module answered undefined (tests/html/smallrt1_import_meta_destroyed_test.zig).
- rc10's test had recorded "" for a third timing: the record was still alive but the host's script was gone.

**Fix**: The adapter's Record keeps the URL ParseModule was given. It equals the script's base URL, because createJavaScriptModuleScript passes the same string to both.

When the host releases such a record while its module is still alive, the adapter keeps it as an orphan:
- off the host's map;
- weak, armed with v8_Global_SetWeakFinalizer, so V8's first pass resets the handle;
- freed by its finalizer at the agent's safe point once the module is collected;
- freed by endAgent if it is still alive then.

onImportMetaUrl answers the host's script while the host has it, and the record's own URL after that.

Check the weak arm's ownership against architecture-whoever-ends-a-weak-arm-inherits-v8-s-reset.md: a dispose ends the arm and cancels a queued finalizer, and there is no ClearWeak path.

**Takeaway**: **When the host releases an engine record, ask whether script can still reach the engine object behind it. If it can, the engine must keep its own copy of whatever its host hooks would read (here the base URL), and free it when the engine object is collected, not when the host's owner goes.**
