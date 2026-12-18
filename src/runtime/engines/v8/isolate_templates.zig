//! V8 Isolate-Local Template Storage
//!
//! An isolate's FunctionTemplates, kept in one of V8's embedder data slots -
//! the isolate's own, as Blink keeps its templates in V8PerIsolateData
//! (`isolate->GetData(gin::kEmbedderBlink)`). Nothing of another isolate
//! reaches them, and they go with their isolate (`cleanupTemplateStorage`,
//! before it is disposed).
//!
//! ## Slot Usage
//!
//! - Slot 0: IsolateAllocator (see isolate_allocator.zig)
//! - Slot 1: IsolateTemplates (this module)
//! - Slot 2: v8_wrapper.cpp's per-isolate data
//! - Slot 3: the innermost binding catch scope (v8_wrapper.cpp)
//!
//! ## One isolate's, on its thread
//!
//! Agents live on several threads (every Browser and every worker has its
//! own, docs/instances.md), and an isolate is used by one thread at a time:
//! its storage is read and written there, without a lock. The template
//! registry (template_registry.zig) was a process-wide table of every
//! isolate's templates under a mutex, and a process-wide generation counter
//! that EVERY agent's end bumped threw away every OTHER isolate's storage -
//! a worker's end on its own thread made the page's next iterator from a new
//! template, so its prototype was not the realm's (instances B2,
//! tests/v8/agent_templates_isolation_test.zig).

const std = @import("std");
const v8 = @import("ffi.zig");

/// Embedder data slot for template storage
/// V8 allows storing arbitrary data per-isolate using slot indices
/// Slot 0 is used by isolate_allocator.zig for allocator storage
// All four of V8's isolate data slots are taken: 0 isolate_allocator.zig, 1 this storage (which also carries the agent's deferred teardown queue for dom_algorithm.zig), 2 v8_wrapper.cpp kIsolateDataSlot, 3 v8_wrapper.cpp kBindingCatchScopeSlot - add a field here, never a slot.
pub const TEMPLATE_SLOT: c_int = 1;

/// A registered interface: the template its objects are made from, and its
/// place in the isolate's registration order - 0 for the first interface
/// registered, kept when the interface registers again. A wrap reads it with
/// the template and asks its realm one bit for it
/// (context_manager.InterfaceObjects): has this realm built the interface
/// object yet?
pub const Registered = struct {
    template: *v8.FunctionTemplate,
    index: u16,
};

/// THE CALL ROOTS (lane seq1, GitHub #505, [ruling seq1-4]): the Globals of
/// the platform objects the binding calls on the agent's stack reached
/// through a property read or an iteration - a dictionary member, a sequence
/// element, a record value, a union arm of one - each kept until the call
/// that converted it returns.
///
/// Such a value converts to the `*Instance` its wrapper holds, and the Global
/// its Get made was released at once (`interface.argHandleIsCopied`). Its
/// wrapper then lived only while script still reached it, and a later
/// conversion of the same call - a getter, a toString, an iterator's next() -
/// can drop that last reference and collect. The collection found the
/// wrapper dead: a requested one finalized the instance in the middle of the
/// call, and every one took the values the instance keeps on traced edges
/// from its wrapper (engine.traceValue, engine.traceChild). A direct argument
/// never had the problem: V8's argument slots root it until the callback
/// returns.
///
/// The three engines keep what a call converted alive for the call: Blink by
/// scanning the stack, where a converted interface argument is a raw `T*` and
/// a sequence a `HeapVector<Member<T>>` (Chromium 8e4f21eb5e, bindings/core/
/// v8/native_value_traits_impl.h:824-827; V8's `gc()` runs with
/// StackState::kMayContainHeapPointers, src/extensions/gc-extension.cc
/// InvokeGC); Gecko by holding a strong reference, since "Sequence and
/// dictionary members ... have to hold a strong ref to the thing being passed
/// down" (firefox 887ab0a342, dom/bindings/Codegen.py:6801-6810,
/// OwningNonNull<T>); WebKit by a Ref<T> in the converted value (4e7a0cf76a,
/// bindings/IDLTypes.h:196 IDLWrapper<T> : IDLType<Ref<T>>,
/// bindings/js/JSDOMConvertInterface.h:77). Crane keeps the Global the
/// conversion already made - Boehm's remedy for an object a native frame
/// still uses ("Destructors, Finalizers, and Synchronization", POPL 2003,
/// section 3.4: keep it reachable for the call).
///
/// A stack, like V8's HandleScopes: each binding frame marks where it began
/// (`enter`) and releases what was kept above its mark when it returns
/// (`leave`), so nested calls nest. One per agent, on its thread, no lock.
pub const CallRoots = struct {
    /// The kept Globals, each frame's above the mark it began at. OWNED:
    /// released by the frame that kept them, or at the storage's end.
    handles: std.ArrayListUnmanaged(*v8.Value) = .empty,
    /// Binding frames on the agent's stack now. With none, nothing is kept:
    /// a conversion a native algorithm makes outside any binding call
    /// releases its Global at once, as before.
    frames: u32 = 0,

    /// Capacity kept between calls once the stack has emptied: a call that
    /// converted a long sequence of platform objects gives the rest back.
    pub const kept_capacity: usize = 64;

    /// A binding frame begins: where its roots will start.
    pub inline fn enter(self: *CallRoots) usize {
        self.frames += 1;
        return self.handles.items.len;
    }

    /// The frame that began at `mark` returns: what it kept goes. With
    /// nothing kept, one compare.
    pub inline fn leave(self: *CallRoots, allocator: std.mem.Allocator, mark: usize) void {
        self.frames -|= 1;
        if (self.handles.items.len > mark or (self.frames == 0 and self.handles.capacity > kept_capacity)) self.release(allocator, mark);
    }

    /// Release every root above `mark`, newest first; with the stack empty,
    /// give back the capacity past `kept_capacity`.
    noinline fn release(self: *CallRoots, allocator: std.mem.Allocator, mark: usize) void {
        while (self.handles.items.len > mark) v8.v8_Value_Dispose(self.handles.pop().?);
        if (self.frames == 0 and self.handles.capacity > kept_capacity) self.handles.shrinkAndFree(allocator, 0);
    }

    /// Keep `handle` for the innermost frame. TAKES the handle: on failure it
    /// is released here and the caller's conversion fails, so that no value
    /// it converted outlives a root it lost.
    pub fn keep(self: *CallRoots, allocator: std.mem.Allocator, handle: *v8.Value) error{OutOfMemory}!void {
        self.handles.append(allocator, handle) catch {
            v8.v8_Value_Dispose(handle);
            return error.OutOfMemory;
        };
    }

    /// The storage's end. `dispose`: release what is still kept - nothing,
    /// unless a frame never returned - before the isolate goes.
    fn deinit(self: *CallRoots, allocator: std.mem.Allocator, dispose: bool) void {
        if (dispose) {
            while (self.handles.pop()) |handle| v8.v8_Value_Dispose(handle);
        }
        self.handles.deinit(allocator);
        self.frames = 0;
    }
};

/// Per-isolate template storage
pub const IsolateTemplates = struct {
    allocator: std.mem.Allocator,
    /// The binding's cache: the template it made for each interface
    /// (createTemplateCached), and each iterable interface's iterator
    /// prototype template ("<Interface> Iterator"). Disposed with the
    /// storage (`deinit`), each once: the ones objects are made from are
    /// also `registered`, and the rest - the iterator prototype templates,
    /// an interface made for a namespace object - are this map's alone.
    templates: std.StringHashMap(*v8.FunctionTemplate),
    /// The template registry (template_registry.register): the template each
    /// interface's objects of this isolate are made from, by interface name,
    /// with the interface's registration index (`Registered`).
    /// The names are BORROWED (the generated interfaces' comptime names); the
    /// templates are disposed with the storage.
    registered: std.StringHashMapUnmanaged(Registered) = .empty,
    /// The agent's deferred teardown queue (engine.AgentOptions.
    /// deferred_teardown), BORROWED from createAgent to the agent's end, for
    /// the "DOM algorithm active" depth every binding entry and callback
    /// invocation counts (dom_algorithm.zig): one load from the isolate, on
    /// the hottest path. Null for an isolate createAgent did not make.
    deferred_teardown: ?*@import("runtime").gc.DeferredTeardown = null,
    /// The agent's record (protocol_agents.AgentRecord), for the thread that
    /// has the isolate entered to find it with no lock
    /// (protocol_agents.fastRecordOf): set by createAgent once the record is
    /// in the agent registry, cleared by forgetAgent when the agent's end
    /// begins - both with the isolate entered on the calling thread - and so
    /// cleared before the record or this storage is freed. Null for an
    /// isolate createAgent did not make.
    agent_record: ?*anyopaque = null,
    /// The host's native memory the agent's objects keep alive
    /// (engine.AgentOptions.external_memory), BORROWED from createAgent to
    /// the agent's end, and what V8 was last told of it
    /// (external_memory.zig): read at the outermost binding exit and each
    /// microtask checkpoint.
    external_memory: ?*@import("runtime").gc.ExternalMemory = null,
    external_reported: usize = 0,
    /// This storage's isolate, for the report (set with `external_memory`).
    external_isolate: ?*anyopaque = null,
    /// The agent's v8::ExternalMemoryAccounter (ffi.ExternalMemoryAccounter,
    /// set with `external_memory`): OWNED, deleted by
    /// external_memory.uninstall at the agent's end.
    external_accounter: ?*anyopaque = null,
    /// The agent's call roots (`CallRoots`; dom_algorithm.zig `Frame` and
    /// `keepForCall`): what the binding calls on its stack keep alive until
    /// they return. Read at every binding entry and exit, beside
    /// `deferred_teardown`.
    call_roots: CallRoots = .{},

    /// Initialize isolate-local template storage
    pub fn init(allocator: std.mem.Allocator) IsolateTemplates {
        return .{
            .allocator = allocator,
            .templates = std.StringHashMap(*v8.FunctionTemplate).init(allocator),
        };
    }

    /// Free the maps. `dispose`: every template either map holds too, each
    /// handle once - one in both maps is one handle.
    ///
    /// This disposed only the registered ones, so a template that was only
    /// in `templates` outlived its storage: every iterable interface's
    /// iterator prototype template (interface.zig, iteratorPrototypeTemplate)
    /// was one Global<FunctionTemplate> left behind per worker realm that
    /// iterated one - a worker realm ends its storage with it - and per
    /// agent for a Window (lane sw1-b2's leaks --atExit: 21 x 16 B from
    /// `V8Interface(Headers).returnNewIterator` on worker threads).
    pub fn deinit(self: *IsolateTemplates, dispose: bool) void {
        if (dispose) self.disposeAll();
        self.call_roots.deinit(self.allocator, dispose);
        self.registered.deinit(self.allocator);
        self.templates.deinit();
    }

    /// Dispose every distinct template the two maps hold.
    fn disposeAll(self: *IsolateTemplates) void {
        var distinct: std.AutoHashMapUnmanaged(*v8.FunctionTemplate, void) = .empty;
        defer distinct.deinit(self.allocator);
        distinct.ensureTotalCapacity(self.allocator, self.registered.count() + self.templates.count()) catch {
            // Out of memory: the registered ones at least, as before.
            var registered = self.registered.valueIterator();
            while (registered.next()) |entry| v8.v8_FunctionTemplate_Dispose(entry.template);
            return;
        };
        var registered = self.registered.valueIterator();
        while (registered.next()) |entry| distinct.putAssumeCapacity(entry.template, {});
        var cached = self.templates.valueIterator();
        while (cached.next()) |template| distinct.putAssumeCapacity(template.*, {});
        var each = distinct.keyIterator();
        while (each.next()) |template| v8.v8_FunctionTemplate_Dispose(template.*);
    }

    /// Get a template by interface name
    pub fn get(self: *IsolateTemplates, name: []const u8) ?*v8.FunctionTemplate {
        return self.templates.get(name);
    }

    /// Store a template for an interface name
    pub fn put(self: *IsolateTemplates, name: []const u8, template: *v8.FunctionTemplate) !void {
        try self.templates.put(name, template);
    }

    /// Check if a template exists for an interface name
    pub fn contains(self: *IsolateTemplates, name: []const u8) bool {
        return self.templates.contains(name);
    }

    /// Get the number of stored templates
    pub fn count(self: *IsolateTemplates) usize {
        return self.templates.count();
    }

    /// Clear all templates (but keep the storage allocated)
    pub fn clear(self: *IsolateTemplates) void {
        self.templates.clearRetainingCapacity();
    }
};

/// The isolate's template storage, made with `allocator` if it has none.
pub fn getOrCreateTemplateStorage(
    isolate: *v8.Isolate,
    allocator: std.mem.Allocator,
) !*IsolateTemplates {
    if (getTemplateStorage(isolate)) |existing| return existing;

    const storage = try allocator.create(IsolateTemplates);
    storage.* = IsolateTemplates.init(allocator);
    v8.v8_Isolate_SetData(isolate, TEMPLATE_SLOT, storage);
    return storage;
}

/// The isolate's template storage, made if it has none: with the isolate's
/// agent allocator (protocol_agents.allocatorOf). An isolate createAgent did
/// not make - the snapshot generator's, a test's own - is given its
/// allocator first (isolate_allocator.initIsolateAllocator); there is no
/// libc fallback. Null when out of memory. On the isolate's own thread.
pub fn storageFor(isolate: *v8.Isolate) ?*IsolateTemplates {
    if (getTemplateStorage(isolate)) |existing| return existing;
    const allocator = @import("protocol_agents.zig").allocatorOf(isolate);
    return getOrCreateTemplateStorage(isolate, allocator) catch null;
}

/// Get template storage for an isolate (returns null if not initialized)
pub fn getTemplateStorage(isolate: *v8.Isolate) ?*IsolateTemplates {
    const data_ptr = v8.v8_Isolate_GetData(isolate, TEMPLATE_SLOT) orelse return null;
    return @ptrCast(@alignCast(data_ptr));
}

/// End the isolate's template storage: its registered templates disposed,
/// its maps and the storage freed, the slot cleared.
///
/// MUST be called BEFORE disposing the isolate, on its thread.
pub fn cleanupTemplateStorage(isolate: *v8.Isolate, _: std.mem.Allocator) void {
    endStorage(isolate, true);
}

/// `cleanupTemplateStorage` without disposing anything: for a test whose
/// templates are synthetic pointers.
pub fn forgetTemplateStorage(isolate: *v8.Isolate) void {
    endStorage(isolate, false);
}

fn endStorage(isolate: *v8.Isolate, dispose: bool) void {
    const storage = getTemplateStorage(isolate) orelse return;
    v8.v8_Isolate_SetData(isolate, TEMPLATE_SLOT, null);
    // The storage's own allocator: the isolate's agent allocator it was made
    // with (`storageFor`).
    const storage_allocator = storage.allocator;
    storage.deinit(dispose);
    storage_allocator.destroy(storage);
}
