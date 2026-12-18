# Architecture: V8 never inline-caches an API getter on the global object

**Date**: 2026-12-17
**Lesson**: Every attribute of a [Global] interface is an accessor of a realm's global object, and V8 never inline-caches an API getter whose holder has dictionary properties - a global always has them - so each read goes through the runtime and runs the getter; an attribute whose value changes only at points the engine knows is read from a cached private instead (FunctionTemplate::NewWithCache), and V8 CHECKs that the private exists.

**Why**: LoadIC::ComputeHandler (src/ic/ic.cc, V8 15.7.112.43) answers LoadIC_SlowStub for a simple API call getter when `!holder->HasFastProperties()`, and a JSGlobalObject keeps its properties in a GlobalDictionary. A getter made by FunctionTemplate::NewWithCache names a private property: LookupIterator::LookupCachedProperty (src/objects/lookup.cc) restarts the lookup for that private on the holder and `CHECK_EQ(state(), DATA)` - the access becomes a data load, which LoadGlobalIC then caches as a property cell. Blink's [CachedAccessor=kWindowDocument] and [CachedAccessor=kWindowProxy] (core/frame/window.idl, LocalWindowProxy::SetupWindowPrototypeChain and UpdateDocumentProperty) and Gecko's [StoreInSlot] do the same for `document`, `window`, `self` and `frames`.

**What Happened**: GitHub #556 measured `document` alone at about 0.14 us on macOS; lane docfast1's Linux row read 2,993 instructions and 192 ns per `document` read, nearly half of a `document.getElementById(...)` call (6,453 instructions), because each read took the slow stub and then resolved its realm through three or four Global handles (realm_global.receiverRealm). With the four attributes as cached accessors - the privates set by bindWindowToGlobal before the accessors are installed, and `document`'s re-pointed by engine.windowDocumentChanged when Window.setDocument replaces the initial about:blank - the counter test read 0 getter calls for 400 reads, where it read 700 before (tests/html/docfast1_read_paths_test.zig).

**Fix**:
1. Make the getter's FunctionTemplate with NewWithCache and a Private::ForApi key (v8_wrapper.cpp v8_Object_SetCachedAccessorPropertyChecked).
2. Set the private on the global (through its proxy: V8 stores it on the JSGlobalObject) BEFORE the accessor exists, and never delete it: a missing private is a V8 CHECK failure, not undefined. Set it to undefined where there is no value yet, and when the value's owner is freed (realm_global.clearInstance).
3. Find every point the value changes (for `document`, Window.setDocument) and update every realm that reads it - an isolated world's global holds its own world's wrapper.
4. The getter still runs for a call of it (`Object.getOwnPropertyDescriptor(window, "document").get.call(w)`) and for a read whose receiver is not the global: keep it exact.

**Takeaway**: **A [Global] attribute read is never inline-cached by V8; for one whose value changes only at points you control, read it from a NewWithCache private set before the accessor is installed - and never let that private be missing.**
