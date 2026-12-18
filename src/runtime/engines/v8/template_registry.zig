//! V8 Template Registry
//!
//! Runtime registry for V8 FunctionTemplates, enabling dynamic wrapping
//! of Zig instances into properly typed V8 objects.
//!
//! ## Problem Solved
//!
//! When a Zig method returns `*runtime.Instance` (e.g., Document.createElement
//! returning an Element), we need to wrap it in a V8 object with the correct
//! prototype chain. This requires:
//!
//! 1. Looking up the interface name from the instance
//! 2. Finding the FunctionTemplate for that interface
//! 3. Creating a new V8 object with that template
//! 4. Binding the object to the Zig instance (platform_anchor.zig: its anchor)
//!
//! ## Usage
//!
//! During interface registration (V8Interface.registerGlobal):
//! ```zig
//! template_registry.register(interface_name, template, isolate);
//! ```
//!
//! When wrapping an instance for return to JavaScript:
//! ```zig
//! const v8_obj = try template_registry.wrapInstanceAsV8Object(
//!     instance,
//!     "Element",
//!     isolate,
//!     context,
//! );
//! ```

const std = @import("std");
const v8 = @import("ffi.zig");
const runtime = @import("runtime");
const instance_bridge = @import("dom").instance_bridge;
const ownership = @import("isolate_ownership.zig");
const interfaces = @import("interfaces");
const specialBinding = @import("interface.zig").specialBinding;
const platform_anchor = @import("platform_anchor.zig");

const log = std.log.scoped(.template_registry);

/// Each isolate's registry is its own: the `registered` map of its template
/// storage (isolate_templates.zig, the isolate's data slot 1), entries that
/// live exactly as long as their isolate and grow with it.
///
/// It was one fixed array of 8,192 (interface, isolate) entries for the whole
/// process, and every isolate registers ~1,260. A file with many shared
/// workers alive at once (workers/modules/shared-worker-options-credentials.html)
/// filled it, and every later registration was DROPPED with a log line - so
/// the next file's dedicated worker found no template for a constructible
/// interface it had just registered, made a second one (createTemplateFresh),
/// and XMLHttpRequestEventTarget.prototype's [[Prototype]] was not that
/// realm's EventTarget.prototype (xhr/idlharness.any.worker.html 151/160
/// after it, 153/160 alone). Then it was a process-wide map of per-isolate
/// maps under a mutex, taken on every wrap of every agent's thread. An
/// isolate's own map cannot fill, needs no lock - an isolate is used on one
/// thread at a time - and nothing of another isolate reaches it (instances
/// B2).
const isolate_templates = @import("isolate_templates.zig");

/// Snapshot mode flag - when true, templates are NOT cached
///
/// This prevents V8's "CheckGlobalAndEternalHandles failed" error during snapshot creation.
/// When in snapshot mode:
/// - Templates are created as Local handles within the current HandleScope
/// - Templates are NOT stored in Zig-side caches (neither template_registry nor per-interface static caches)
/// - V8 serializes only the attached constructors on the global object
/// - At load time, templates are recreated from the snapshot context
///
/// ## Why This Works
///
/// V8 snapshots serialize the JavaScript heap, including constructor functions attached to
/// the global object. The template caches are Zig-side caching - not needed for snapshot creation.
/// By only creating Local handles (not Global), V8 has nothing to complain about.
///
/// ## No writer is left
///
/// The snapshot generator once set it around `initializeBindings`; nothing
/// sets it now (lane hookfreeze2, 2026-11-03: no assignment anywhere in src/
/// or tests/), so it is a constant: a process-wide `var` that nothing writes
/// was a mutable global for no reason. A snapshot mode that comes back is a
/// process start-up choice - a `Hook(bool)` the generator installs while the
/// process starts (src/process/hook.zig).
pub const snapshot_mode = false;

/// End `isolate`'s template storage without disposing anything: for a test
/// whose templates are synthetic pointers. An agent's own end disposes its
/// templates (isolate_lifecycle: isolate_templates.cleanupTemplateStorage).
pub fn forgetIsolateForTest(isolate: *v8.Isolate) void {
    isolate_templates.forgetTemplateStorage(isolate);
}

/// How many interfaces `isolate` has registered.
///
/// Exposed for tests and diagnostics: the count is what distinguishes a genuine
/// re-registration (updates in place) from an append.
pub fn registeredCount(isolate: *v8.Isolate) usize {
    const storage = isolate_templates.getTemplateStorage(isolate) orelse return 0;
    return storage.registered.count();
}

/// Register a FunctionTemplate for an interface
///
/// Called by V8Interface.registerGlobal after creating the template.
/// This allows later wrapping of instances via wrapInstanceAsV8Object.
///
/// **Snapshot Mode**: When `snapshot_mode` is true, templates ARE still registered
/// for deduplication purposes (ensuring parent templates are reused). The Global
/// handles will be cleared by v8_Snapshot_ClearGlobalHandles() before CreateBlob().
pub fn register(
    interface_name: []const u8,
    template: *v8.FunctionTemplate,
    isolate: *v8.Isolate,
) void {
    // NOTE: We register even in snapshot_mode for deduplication of parent templates.
    // The handles will be cleared by v8_Snapshot_ClearGlobalHandles() before CreateBlob().

    // One entry per (interface, isolate): V8 Global<FunctionTemplate> handles
    // are isolate-scoped and cannot be shared, and each isolate's entries are
    // in its own storage. Registering the same interface again in the same
    // isolate replaces its entry.
    const storage = isolate_templates.storageFor(isolate) orelse {
        log.err("template registry: out of memory registering '{s}'", .{interface_name});
        return;
    };
    // A new name takes the next registration index (isolate_templates.
    // Registered); a re-registration keeps its own. Nothing is ever removed,
    // so the indices of an isolate are 0 to its count - 1.
    const slot = storage.registered.getOrPut(storage.allocator, interface_name) catch {
        log.err("template registry: out of memory registering '{s}'", .{interface_name});
        return;
    };
    if (!slot.found_existing) slot.value_ptr.index = @intCast(storage.registered.count() - 1);
    slot.value_ptr.template = template;
}

/// Get a registered FunctionTemplate by interface name for the current isolate
///
/// IMPORTANT: Templates are isolate-specific! This function only returns
/// templates that were registered for the current V8 isolate.
/// This is critical for multi-isolate scenarios (Workers, etc.).
pub fn getTemplate(interface_name: []const u8) ?*v8.FunctionTemplate {
    const current_isolate = v8.v8_Isolate_GetCurrent();
    return getTemplateForIsolate(interface_name, current_isolate);
}

/// Get a registered FunctionTemplate by interface name for a specific isolate
///
/// Templates are isolate-specific in V8. A Global<FunctionTemplate> created
/// in one isolate cannot be used in another isolate. This function ensures
/// we only return templates that match the specified isolate.
pub fn getTemplateForIsolate(interface_name: []const u8, isolate: ?*v8.Isolate) ?*v8.FunctionTemplate {
    // If no isolate provided, can't match
    const key = isolate orelse return null;
    const storage = isolate_templates.getTemplateStorage(key) orelse return null;
    const registered = storage.registered.get(interface_name) orelse return null;
    return registered.template;
}

/// The registry's entry for `interface_name` in `isolate`: its template and
/// its registration index (isolate_templates.Registered), or null when the
/// isolate registered none under that name.
pub fn getRegisteredForIsolate(interface_name: []const u8, isolate: ?*v8.Isolate) ?isolate_templates.Registered {
    const key = isolate orelse return null;
    const storage = isolate_templates.getTemplateStorage(key) orelse return null;
    return storage.registered.get(interface_name);
}

/// [interface_prototypes] A realm builds its interface objects on first read
/// (context_manager.InterfaceObjects): build `interface_name`'s
/// before the realm's first wrapper of it - the lazy global's getter does
/// the same work (global_constructor_handler.lazyConstructGetter), and a
/// built one is found marked and handed back as it is. Once per interface
/// per realm: the interface's registration index is recorded after, built or
/// not, so an interface that has no interface object to build (none is
/// registered under its name) costs the search once. Out of memory to record
/// it, the next wrap searches again - the same answer. The check is a bit at
/// that index (context_manager.InterfaceObjects): it runs on every wrap.
inline fn ensureInterfaceObjectBuilt(
    entry: *@import("context_manager.zig").ContextEntry,
    index: u16,
    interface_name: []const u8,
    isolate: *v8.Isolate,
    context: *v8.Context,
) void {
    if (entry.interface_objects.isBuilt(index)) return;
    buildInterfaceObject(entry, index, interface_name, isolate, context);
}

/// The first wrap of an interface in a realm: build its interface object, or
/// find it built, and record the interface's index.
fn buildInterfaceObject(
    entry: *@import("context_manager.zig").ContextEntry,
    index: u16,
    interface_name: []const u8,
    isolate: *v8.Isolate,
    context: *v8.Context,
) void {
    @branchHint(.cold);
    if (@import("interface_bindings.zig").materializeInterfaceObjectByName(interface_name, isolate, context)) |constructor| {
        v8.v8_Function_Dispose(constructor);
    }
    entry.interface_objects.markBuilt(entry.allocator, index);
}

/// Wrap a Zig runtime.Instance into a V8 Object with the correct prototype
///
/// This is the key function for returning interface instances from methods.
/// It creates a V8 object with the correct FunctionTemplate (prototype chain)
/// and binds it to the Zig instance (the wrapper's anchor).
///
/// **Now with wrapper identity caching!** Returns the same V8 wrapper for the
/// same Zig instance, solving the querySelector identity problem.
///
/// ## Parameters
/// - instance: The Zig instance to wrap
/// - interface_name: Name of the interface (e.g., "Element", "Document")
/// - isolate: V8 isolate
/// - context: V8 context
///
/// ## Returns
/// A V8 Object wrapping the instance (cached if already wrapped, new if first time),
/// BORROWED: the wrapper cache's own handle, which it holds weakly (unless
/// something holds the wrapper strongly, see wrapper_cache.shouldBeStrong). Take
/// a reference of your own - read it into a Local, or `v8_Global_Clone` it -
/// before anything that can allocate on the V8 heap: a collection in between can
/// take a wrapper nothing else reaches, and its first pass empties this handle.
pub fn wrapInstanceAsV8Object(
    instance: *runtime.Instance,
    interface_name: []const u8,
    isolate: *v8.Isolate,
    context: *v8.Context,
) !*v8.Object {
    // Reached both from inside V8 callbacks (where the isolate is current by
    // construction) and from Crane's own code creating wrappers eagerly, which is
    // the half worth checking.
    ownership.assertOwned(isolate, "template_registry.wrapInstanceAsV8Object");

    // An isolated world's realm (protocol_worlds.zig): its own wrapper of
    // every platform object, nodes and its Window included, in its own world
    // cache. Two loads decide it for a Browser that has made no world.
    const protocol_worlds = @import("protocol_worlds.zig");
    const in_world = protocol_worlds.realmMayHaveWorlds(instance.ctx) and protocol_worlds.worldOfContext(context) != 0;
    if (in_world) {
        if (interface_name.len == "Window".len and std.mem.eql(u8, interface_name, "Window")) {
            // The world realm's global, which its cache keeps for the Window
            // it is bound to - never the main world's (boundGlobal).
            const world_realm = @import("context_manager.zig").get(context) orelse return error.WindowHasNoGlobal;
            const storage = world_realm.getV8WrapperCacheStorage() orelse return error.WindowHasNoGlobal;
            const cache: *@import("wrapper_cache.zig").WrapperCache = @ptrCast(@alignCast(storage));
            return cache.get(instance) orelse error.WindowHasNoGlobal;
        }
    }

    // ========================================
    // SPECIAL CASE: Window instances with bound V8 global
    // ========================================
    // Window instances ARE the V8 global object in their realm.
    // When contentWindow is accessed from another realm, we need to return
    // the actual V8 global (which has DOMRectReadOnly, etc. on it).
    // The length first (conversions.instanceToV8Checked says why).
    // A Window with no global to answer with (torn down) is never given an
    // ordinary wrapper: that wrapper's cache would free it - a second
    // destructor run and its slot returned - at its own realm's end (lane
    // winslot1, E3). conversions.instanceToV8Checked answers null for it.
    if (interface_name.len == "Window".len and std.mem.eql(u8, interface_name, "Window")) {
        const bound_global = @import("dom").window_globals.boundGlobal(instance) orelse return error.WindowHasNoGlobal;
        return @ptrCast(bound_global);
    }

    // (A Document is a node: its one wrapper is the node's bound wrapper,
    // below. Its impl's own bound-wrapper slot was never set.)

    // ========================================
    // SPECIAL CASE: DOM Nodes with bound V8 wrapper (for cross-context identity)
    // ========================================
    // When a DOM node is wrapped in one context and accessed from another
    // (e.g., MutationObserver callback sees element created in parent context),
    // we need to return the SAME wrapper to ensure JavaScript === identity works.
    // The node's wrapper slot (engine.NodeWrapperSlot), reached through
    // runtime.lifetime.slotOf: the adapter never names NodeBase's field. The
    // slot holds the wrapper itself - a TracedReference - and its address is
    // the handle (node_wrappers, the wrapper redesign's P2 and P4).
    if (!in_world) {
        if (@import("node_wrappers.zig").wrapperOfInstance(instance)) |bound_wrapper| return bound_wrapper;
    }

    // ========================================
    // CACHE LOOKUP: Check if we already have a wrapper for this instance
    // ========================================
    const ctx_mgr = @import("context_manager.zig");
    if (ctx_mgr.get(context)) |runtime_ctx| {
        if (runtime_ctx.getV8WrapperCacheStorage()) |cache_storage| {
            const WrapperCache = @import("wrapper_cache.zig").WrapperCache;
            const cache: *WrapperCache = @ptrCast(@alignCast(cache_storage));

            // Cache hit: the one wrapper this instance has in this realm,
            // returned as it is.
            //
            // Nothing else may happen to it here. Its prototype was fixed when
            // it was made - the interface's prototype on the fresh-wrap path
            // below, NewTarget's for an object a constructor made (WebIDL
            // "internally create a new object implementing the interface",
            // GetPrototypeFromConstructor) - and resetting it to
            // `globalThis[interface_name].prototype` on every hand-back turned
            // an instance of `class MyEvent extends Event` into a plain Event
            // the first time it reached a listener
            // (crane/c5-subclass-wrapper-keeps-prototype.html).
            //
            // And the cache holds this wrapper WEAKLY: only script keeps it,
            // and between two hand-backs script may not. Anything that
            // allocates on the V8 heap before the caller takes its own
            // reference can run a collection that takes the wrapper - its
            // first-pass callback empties this very handle. The reset did:
            // v8_GetGlobalPrototype makes a string (and may materialize the
            // interface object) before SetPrototype read the handle, which
            // was then empty - "member call on null pointer of type
            // 'v8::Object'" in v8_Object_SetPrototype, for a MessageEvent
            // handed to a listener after it had been wrapped once, in
            // workers/semantics/structured-clone/dedicated.html: 7 runs in 48
            // after the eleven worker files that precede it in a sweep shard,
            // each one an emptied handle right after the lookup.
            if (cache.get(instance)) |cached_wrapper| return cached_wrapper;
        }
    }

    // ========================================
    // CACHE MISS: Create new wrapper
    // ========================================

    // Only where a wrapper cache will own it. Every caller BORROWS the
    // wrapper this answers - the cache's handle, freed with the instance -
    // so a context the context manager does not know has nowhere to put
    // one: a realm whose end took it out of the manager while its realm
    // finalizers drain (a body read dropped there made its stream's and its
    // controller's), or a context no realm was made for. The wrapper made
    // there anyway was a Global<Object> nobody disposed, its instance marked
    // wrapped for good (so the conservative paths kept its slot) and, for a
    // node, bound to a NodeBase no cache would clear (tests-v8's state
    // survey, lane v8state1; tests/v8/wrap_needs_cache_test.zig). No wrapper
    // then: conversions.instanceToV8Checked answers undefined, which the
    // realm's end already expects of a wrap there. Blink, likewise, makes a
    // wrapper only in a world with a DOMDataStore to hold it
    // (DOMDataStore::SetWrapper).
    const entry = ctx_mgr.getEntry(context) orelse return error.NoWrapperCache;
    if (entry.runtime_ctx.getV8WrapperCacheStorage() == null) return error.NoWrapperCache;

    // Look up the FunctionTemplate for this interface
    // First try the template registry (for templates already registered for this isolate)
    // Then fall back to on-demand creation for interfaces not yet registered
    // The registry's entry carries the interface's registration index, which
    // the realm's built-interface-object check below reads (no hash).
    const current_isolate = v8.v8_Isolate_GetCurrent();
    const registered = getRegisteredForIsolate(interface_name, current_isolate) orelse blk: {
        // Template not registered for this isolate - try on-demand creation
        // This handles multi-isolate scenarios (Workers) where templates are isolate-specific
        const interface_bindings = @import("interface_bindings.zig");
        if (interface_bindings.createTemplateOnDemandByName(interface_name, isolate) != null) {
            // It registered what it made, under this name, in `isolate`.
            if (getRegisteredForIsolate(interface_name, isolate)) |made| break :blk made;
        }
        // Template still not found - interface not implemented or not registered
        return error.TemplateNotRegistered;
    };
    const template = registered.template;

    // The wrapper: a new instance of the interface's instance template in
    // this realm's context (InstanceTemplate()->NewInstance(), never
    // Function::NewInstance(), which calls the constructor callback -
    // "Illegal constructor" for an interface with none, HTMLCollection or
    // Navigator). Its [[Prototype]] is the realm's interface prototype object
    // (WebIDL "internally create a new object implementing the interface"
    // step 2.1), as V8 instantiates this template there - never a read of
    // the global property script may have replaced (lane gcp1;
    // v8_FunctionTemplate_NewWrapper says how). ONE call, whose one Global is
    // the wrapper's.
    //
    // [interface_prototypes] A realm builds its interface objects when script
    // first reads them (interface_bindings.installExposedConstructs): it
    // builds this one first, so the prototype has everything WebIDL puts on
    // it whether or not script read the global.
    ensureInterfaceObjectBuilt(entry, registered.index, interface_name, isolate, context);
    const v8_object = v8.v8_FunctionTemplate_NewWrapper(template, context) orelse {
        return error.ObjectCreationFailed;
    };

    // The link: the wrapper reaches its instance through an anchor on the
    // agent's C++ heap (v8::Object::Wrap; platform_anchor.zig, Blink's
    // V8DOMWrapper::SetNativeInfo) - no template but a realm's global's has
    // an internal field. Not a node's here: its anchor is made at the cache
    // step below (WrapperCache.set -> node_wrappers.adopt, design 4.2).
    const bound = if (in_world) platform_anchor.bindInWorld(isolate, v8_object, instance) else platform_anchor.bind(isolate, v8_object, instance);
    if (!bound) {
        v8.v8_Object_Dispose(v8_object);
        return error.ObjectCreationFailed;
    }
    // [wrap_tracking]: an object reaches the instance from here, whatever
    // the cache step below makes of it - cached, discarded after a failed
    // insert, or bound to the NodeBase with no cache at all.
    runtime.instance_lifecycle.markWrapped(instance);

    // Realm-dependent non-configurable members cannot live on an isolate's
    // shared template. The dispatcher has no work for all other interfaces.
    @import("interface_bindings.zig").installConditionalUnforgeablesByName(interface_name, isolate, context, v8_object);

    // For legacy platform objects, wrap in a Proxy to ensure correct
    // [[OwnPropertyKeys]] enumeration order per WebIDL §3.9.6.
    const final_object = if (std.mem.eql(u8, interface_name, "Location")) blk: {
        // The cache takes the exotic object's single identity from creation.
        // The proxy owns the ordinary target once its temporary handle goes.
        defer v8.v8_Object_Dispose(v8_object);
        const realm = ctx_mgr.get(context) orelse return error.ObjectCreationFailed;
        const location = try @import("engine").createLocationObject(realm, runtime.JSValue.fromHandle(v8_object));
        break :blk @as(*v8.Object, @ptrCast(@alignCast(location.value.handle.ptr)));
    } else if (isLegacyPlatformObject(interface_name)) blk: {
        const lpo_proxy = @import("legacy_platform_object_proxy.zig");
        const proxy = lpo_proxy.wrapInProxy(v8_object, isolate, context, hasNamedPropertySetter(interface_name));
        // The proxy holds its target, and nothing below uses the target's own
        // handle - kept, it was one leaked Global per legacy platform object
        // (every HTMLCollection, NodeList, ...), each pinning its page.
        if (proxy != v8_object) v8.v8_Object_Dispose(v8_object);
        break :blk proxy;
    } else v8_object;

    // Note: v8_FunctionTemplate_NewWrapper returns a Global<Object>* handle,
    // so final_object is already persistent across HandleScopes.

    // ========================================
    // CACHE THE WRAPPER: Store for future lookups
    // ========================================
    const is_iframe = std.mem.eql(u8, interface_name, "HTMLIFrameElement");
    if (ctx_mgr.get(context)) |runtime_ctx| {
        if (runtime_ctx.getV8WrapperCacheStorage()) |cache_storage| {
            const WrapperCache = @import("wrapper_cache.zig").WrapperCache;
            const cache: *WrapperCache = @ptrCast(@alignCast(cache_storage));

            // Cache the final object (Proxy for LPOs, target for others). The
            // cache owns the instance through it from here - and the
            // wrapper's counted reference (refcount step 4) is taken only
            // once the insert succeeded (WrapperCache.set). A failed insert
            // is this wrap's failure: handing the wrapper back anyway left
            // the instance owned by nothing, and the caller's error path
            // never ran (Codex row 15 Q22: an OOM trial leaked a stream graph
            // and an AbortController). The wrapper made here goes, its
            // fields cleared first so nothing can reach the instance
            // through it.
            // A node's wrapper moves into its own slot (`final_object`'s
            // box goes): the handle `set` answers is the one to hand back.
            const held = cache.set(instance, final_object, isolate) catch |err| {
                if (err == error.AlreadyWrapped) {
                    // Wrapped while this one was being made: that wrapper is
                    // the instance's one wrapper.
                    if (cache.existingWrapper(instance)) |existing| {
                        discardUncachedWrapper(final_object);
                        return existing;
                    }
                }
                // A node of an agent that runs no more script
                // (engine.releaseNodeWrappers) is wrapped no more: expected.
                if (err != error.AgentEnded) log.warn("the wrapper of a {s} was not cached: {s}", .{ interface_name, @errorName(err) });
                discardUncachedWrapper(final_object);
                // [wrap_tracking]: the object discarded here may have been
                // the instance's only one - then nothing reaches it, and the
                // mark made above must say so (lane flakes4, queue 85).
                cache.discardedBind(instance);
                return err;
            };
            if (is_iframe) {
                log.debug("[wrapInstanceAsV8Object] Cached iframe instance={*} in cache={*}", .{ instance, cache });
            }
            // A document's new wrapper - any world's - gets the named
            // shadows of the names its document already supports (lane
            // docfast1; Document's binding, `installNamedShadows`): a parsed
            // or a script-made document may have named elements before its
            // first wrap. The length first: every wrap passes here.
            if (interface_name.len >= "Document".len and std.mem.endsWith(u8, interface_name, "Document") and isDocumentInterface(interface_name)) {
                @import("interface_bindings.zig").Document.installNamedShadows(instance, held) catch |err| {
                    log.warn("a document's wrapper has not every named property shadow: {s}", .{@errorName(err)});
                };
            }
            return held;
        } else {
            if (is_iframe) {
                log.debug("[wrapInstanceAsV8Object] NO cache storage for iframe instance={*}", .{instance});
            }
        }
    } else {
        if (is_iframe) {
            log.debug("[wrapInstanceAsV8Object] ctx_mgr.get returned null for iframe instance={*}", .{instance});
        }
    }

    return final_object;
}

/// Whether a wrapper of interface `interface_name` is a Document's: Document
/// (HTMLDocument is its alias) and XMLDocument, which inherits it.
fn isDocumentInterface(interface_name: []const u8) bool {
    return std.mem.eql(u8, interface_name, "Document") or std.mem.eql(u8, interface_name, "XMLDocument");
}

/// A wrapper `wrapInstanceAsV8Object` made but could not cache: severed (a
/// proxy's target is), so script that already reached it - nothing has yet -
/// finds no instance through it, and its handle released.
fn discardUncachedWrapper(wrapper: *v8.Object) void {
    platform_anchor.sever(wrapper);
    v8.v8_Object_Dispose(wrapper);
}

/// Get the interface name from an Instance
///
/// This looks at the instance's vtable to determine which interface it belongs to.
/// Compares vtable addresses against known vtables to identify the interface.
pub fn getInstanceInterfaceName(instance: *runtime.Instance) []const u8 {
    // Safety check: validate instance pointer before dereferencing vtable
    if (@intFromPtr(instance) < 0x1000) {
        // Invalid pointer - return generic name
        return "Object";
    }

    // The interface knows its own name; the vtable carries it (runtime.VTable.name,
    // set from Meta.name by buildVTable).
    //
    // This replaced ~400 lines of hand-maintained
    //     if (inst_vtable == &interfaces.X.vtable) return "X";
    // branches ending in `return "Element"` for anything unlisted. That chain
    // covered 139 of 1,263 interfaces, so the other 1,124 were wrapped with
    // Element's template: window.performance was `[object Element]` with no
    // now(), and so were navigator and screen. A lookup table parallel to the
    // generated interfaces could only ever drift; the name travels with the
    // vtable instead.
    return instance.vtable.name;
}

// ============================================================================
// Legacy Platform Object Detection
// ============================================================================

/// The legacy platform objects that support NAMED properties - an interface
/// whose binding has a named property getter, its own or inherited (WebIDL
/// 3.9), or Crane's own: CSSStyleDeclaration's camelCase CSS properties
/// (call_namedItem / call_setNamedItem). Their
/// wrapper is a Proxy, so that [[OwnPropertyKeys]] answers in WebIDL's order
/// (3.9.6: supported indices, then supported names, then own string keys,
/// then symbols): V8 lists a named interceptor's names AFTER the object's
/// own string keys (KeyAccumulator::CollectOwnPropertyNames, 13.1 keys.cc).
///
/// A legacy platform object with an indexed getter and no named one - NodeList
/// and RadioNodeList, DOMTokenList, DOMStringList, DOMRectList,
/// StyleSheetList, CSSRuleList, MediaList, FileList, TouchList,
/// DataTransferItemList - is NOT wrapped (tests/v8/indexed_property_semantics_
/// test.zig checks that none of them has a named getter). V8's own order is already
/// WebIDL's for it: an object's elements, then its indexed interceptor's
/// indices, then its own string keys, then symbols - and it can have no own
/// elements, since its indexed definer rejects every array index (3.9.3
/// [[DefineOwnProperty]] step 1, no indexed setter). Unwrapped, V8 reaches its
/// indexed interceptor from the inline cache (LoadIndexedInterceptorIC) where
/// a proxy went through the runtime on every `list[i]`
/// (Runtime_GetPropertyWithReceiver, JSProxy::GetProperty) and every `i in
/// list` called the proxy's `has` trap, which looked up and called
/// Reflect.has: 55% of an Array.prototype.indexOf over a NodeList (gc_bench
/// profile, 2026-10-11; NodeList-static-length-getter-tampered-indexOf-*.html
/// do ~2.5e8 of them). And its [[Set]] and [[DefineOwnProperty]] are then
/// V8's with the interceptors, as WebIDL says: a sloppy-mode `list[0] = x`
/// fails quietly and Object.defineProperty(list, "0", ...) throws a
/// TypeError, where the proxy's set trap threw in sloppy mode too and its
/// defineProperty trap (Reflect.defineProperty) answered success
/// (webidl/ecmascript-binding/legacy-platform-object/DefineOwnProperty.html).
///
/// HTMLTableSectionElement ("has rows collection" - but `rows` is an
/// attribute), Selection and MimeType have neither kind of getter, and
/// wrapping them only cost them the proxy's semantics.
const legacy_platform_objects = .{
    interfaces.HTMLCollection,
    interfaces.HTMLFormControlsCollection,
    interfaces.HTMLOptionsCollection,
    interfaces.NamedNodeMap,
    interfaces.Storage,
    interfaces.Plugin,
    interfaces.PluginArray,
    interfaces.MimeTypeArray,
    // Named properties of Crane's binding, not of the IDL. Unwrapped, V8 runs
    // its named setter interceptor before a prototype accessor, so
    // `style.cssText = ...` set an unknown property "css-text" instead
    // (content-security-policy/style-src/style-src-inline-style-with-csstext
    // .html); the proxy's set trap finds the accessor first.
    interfaces.CSSStyleDeclaration,
    // NOTE: Window is NOT included here because it's the global object
    // and wrapping it in a Proxy breaks method invocation semantics.
    // Window's OwnPropertyKeys order needs special handling in V8 C++.
};

/// Whether an interface's wrapper is a Proxy: a legacy platform object with
/// named properties (see legacy_platform_objects).
pub fn isLegacyPlatformObject(interface_name: []const u8) bool {
    inline for (legacy_platform_objects) |Interface| {
        if (std.mem.eql(u8, interface_name, Interface.Meta.name)) return true;
    }
    return false;
}

/// Whether a proxied legacy platform object's interface has a named property
/// setter (WebIDL 3.9.2 [[Set]] step 1.2: then every String P assigned on
/// the object itself goes to it) - from its Meta.special_operations, as the
/// binding installs it, never from its name. Not CSSStyleDeclaration's:
/// those stand in for attributes, reached through the prototype chain
/// (crane_css_properties).
pub fn hasNamedPropertySetter(interface_name: []const u8) bool {
    inline for (legacy_platform_objects) |Interface| {
        if (std.mem.eql(u8, interface_name, Interface.Meta.name)) {
            const binding = comptime specialBinding(Interface);
            return comptime binding.named_setter != null and !binding.crane_css_properties;
        }
    }
    return false;
}
