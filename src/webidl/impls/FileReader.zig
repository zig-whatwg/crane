//! Implementation for FileReader interface
//!
//! File API §6.2: The FileReader API
//! https://w3c.github.io/FileAPI/#APIASynch
//!
//! A FileReader reads a Blob through its "read operation": the state and
//! result change as the steps say, and loadstart, progress, load or error,
//! and loadend are fired as tasks on the file reading task source, in the
//! reader's relevant realm (`engine.runTaskInRealm`). abort() terminates the
//! operation, and a task it queued then does nothing.
//!
//! The reader's event handlers live in EventTarget's map, as every
//! EventTarget's do.

const std = @import("std");
const invariant = @import("invariant");
const webidl = @import("webidl");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const typedefs = @import("typedefs");
const dictionaries = @import("dictionaries");
const engine = @import("engine");
const file = @import("file");
const FileReader = interfaces.FileReader;
const same_object = @import("dom").same_object;
const blob_bytes = @import("dom").blob_bytes;
const InternalStateAccessor = @import("webidl").utils.InternalStateAccessor;

pub const State = FileReader.State;

pub const ImplError = error{
    NotImplemented,
    InvalidStateError,
    OutOfMemory,
};

/// fr's state.
const ReadyState = enum(u16) { empty = 0, loading = 1, done = 2 };

/// The read method, which "package data" switches on.
const ReadType = enum { array_buffer, binary_string, text, data_url };

pub const InternalState = struct {
    allocator: std.mem.Allocator,

    /// fr's state: "empty", "loading" or "done".
    state: ReadyState = .empty,
    /// The reader this state is: the owner of the edges below.
    reader: ?*runtime.Instance = null,
    /// fr's result is non-null: the string or ArrayBuffer a read made, kept
    /// by an edge from the reader's wrapper (`result_slot`,
    /// engine.traceValue), never a root. Held as a root (an engine.Owned), a
    /// finished reader's result kept its realm alive for as long as the
    /// reader's instance lived - a removed frame whose own global held the
    /// reader was never collected.
    has_result: bool = false,
    /// fr's error: null, or the DOMException a failed read set, kept by an
    /// edge from the reader's wrapper (`error_slot`, engine.traceChild).
    error_instance: ?*runtime.Instance = null,
    /// The read operation whose tasks are queued, from the read method until
    /// its last task runs or abort() terminates it.
    operation: ?*ReadOperation = null,
    /// On its realm's `.file_reader_reads` list while a read is in flight
    /// (`operation`), from the read method to the read's end (`readEnded`):
    /// the global's teardown reaches the read there (`endReadsIn`). Only the
    /// reads in flight: a reader listed until its own teardown made the list
    /// as long as the readers the collector had not taken yet, and each
    /// teardown's forgetObject scanned it (the cost pair at 983070773:
    /// blob.filereader-memory instructions 1.145).
    listed: bool = false,

    pub fn init(allocator: std.mem.Allocator) !*InternalState {
        const self = try allocator.create(InternalState);
        self.* = .{ .allocator = allocator };
        return self;
    }

    pub fn deinit(self: *InternalState) void {
        // A read in flight when the reader goes: its tasks do nothing.
        if (self.operation) |op| op.terminate();
        self.operation = null;
        self.setResult(null);
        self.setError(null, null);
        self.allocator.destroy(self);
    }

    /// Set fr's result, taking `value`: the reader's wrapper keeps it from
    /// here, and the hold `value` is goes.
    fn setResult(self: *InternalState, value: ?engine.Owned) void {
        const reader = self.reader orelse {
            if (value) |v| v.release();
            return;
        };
        if (value) |v| {
            defer v.release();
            // A value the reader could not keep is not its result (lane
            // traceerr1): `result` reads null, never a value no edge keeps.
            engine.traceValueChecked(reader, v.value, result_slot) catch return;
            self.has_result = true;
        } else if (self.has_result) {
            engine.forgetTracedChild(reader, result_slot);
            self.has_result = false;
        }
    }

    /// Set fr's error to `instance`, taking `value` (its wrapper): the
    /// reader's wrapper keeps it from here.
    fn setError(self: *InternalState, value: ?engine.Owned, instance: ?*runtime.Instance) void {
        // The hold goes only once the edge is drawn: until then it is what
        // keeps the exception.
        defer if (value) |v| v.release();
        const reader = self.reader orelse return;
        if (instance) |exception| {
            // An exception the reader could not keep is not its error (lane
            // traceerr1): the pointer would outlive the exception's wrapper.
            engine.traceChildChecked(reader, exception, error_slot) catch return;
        } else if (self.error_instance != null) {
            engine.forgetTracedChild(reader, error_slot);
        }
        self.error_instance = instance;
    }
};

/// The hooks this type owns (src/dom), installed once, at process start, by
/// crane.Process through the generated interface.
pub fn installHooks() void {
    // A discarded global - its document destroyed, its worker ended - ends
    // its readers' reads (`endReadsIn`). A global teardown step, not a
    // document step: the Window an initial about:blank hands to the next
    // document keeps its readers, as Blink's reused LocalDOMWindow gets no
    // ContextDestroyed (dom.unloading_cleanup), and a page the back/forward
    // cache keeps is not discarded.
    @import("dom").unloading_cleanup.installGlobalTeardown(&endReadsIn);
}

/// A global teardown step - a document's destruction, a worker's end:
/// `realm`'s global is discarded, and each of its readers' reads in flight is terminated,
/// its state "done", its tasks doing nothing, and its hold on the reader
/// (`ReadOperation.keep`) ended now. A destroyed document's tasks never run
/// (HTML "destroy a document" step 5): the read's tasks, global tasks of the
/// reader's Window, are dropped, and a drop may not call the engine, so a
/// hold left to them outlived the document - a removed frame's reader lived
/// for as long as script held the frame's Window (lane keepaudit1, queue
/// 245: +1 live per frame in gc_bench). The File API defines no step for it
/// (its unloading cleanup steps remove blob URL entries alone); the browsers
/// end the read at the context's destruction:
/// - Blink FileReader::ContextDestroyed (core/fileapi/file_reader.cc):
///   `task_state_ = nullptr; Terminate();` - Terminate cancels the loader
///   and sets the state to DONE - and its ActiveScriptWrappableManager keeps
///   no wrapper of a destroyed context (ScriptWrappableIsActive);
/// - WebKit FileReader::stop() (Source/WebCore/fileapi/FileReader.cpp):
///   clears the pending tasks, cancels the loader, `m_state = DONE`.
/// No event fires: the realm runs no more script for it. The list is the
/// realm's own, so a worker's end - on its own thread - reaches only its
/// own readers.
fn endReadsIn(realm: runtime.Context) void {
    const readers = realm.objects(.file_reader_reads);
    // Backwards: nothing here takes a reader off the list (`listed` is
    // cleared and the list emptied once, after), but stay safe if a release
    // did.
    var i = readers.items.len;
    while (i > 0) {
        i -= 1;
        if (i >= readers.items.len) continue;
        const reader: *runtime.Instance = @ptrCast(@alignCast(readers.items[i]));
        const internal = getInternal(reader) orelse continue;
        internal.listed = false;
        const op = internal.operation orelse continue;
        internal.operation = null;
        internal.state = .done;
        op.terminate();
    }
    readers.clearRetainingCapacity();
}

/// fr's read is over - it finished, failed, was aborted, or its realm's
/// tasks stopped: fr names no operation, and the global's teardown has no
/// read of it left to end, so fr leaves its realm's reads list.
fn readEnded(reader: *runtime.Instance, internal: *InternalState) void {
    internal.operation = null;
    if (!internal.listed) return;
    internal.listed = false;
    reader.ctx.forgetObject(.file_reader_reads, reader);
}

/// Get internal state from instance using shared accessor
const Accessor = InternalStateAccessor(InternalState, State, *runtime.Instance);

fn getInternal(instance: *runtime.Instance) ?*InternalState {
    return Accessor.get(instance);
}

/// FileReader's own teardown: the generated chain runs EventTarget's after it.
pub fn deinitOwn(instance: *runtime.Instance) void {
    const state = instance.getState(State);
    if (state.own._internal) |internal| {
        state.own._internal = null;
        if (internal.listed) instance.ctx.forgetObject(.file_reader_reads, instance);
        internal.deinit();
    }
    // The event handlers and listeners go with EventTarget's state. GC layer
    // handles slab freeing - do NOT call runtime.Instance.deinit().
}

/// Constructor implementation
///
/// Spec: https://w3c.github.io/FileAPI/#dom-filereader-filereader
///
/// "The FileReader() constructor, when invoked, must return a new FileReader
/// object" - its state "empty", its result and error null.
pub fn call_constructor(instance: *runtime.Instance) !void {
    const ctx = instance.ctx;
    const internal = try InternalState.init(ctx.allocator);
    internal.reader = instance;
    instance.getState(State).own._internal = internal;
}

/// The readyState getter steps: 0 for "empty", 1 for "loading", 2 for
/// "done".
pub fn get_readyState(instance: *runtime.Instance) anyerror!u16 {
    const internal = getInternal(instance) orelse return @backingInt(ReadyState.empty);
    return @backingInt(internal.state);
}

/// The result getter steps are to return this's result. The reader keeps
/// holding it; the binding gets a hold of its own.
pub fn get_result(instance: *runtime.Instance) anyerror!?typedefs.DOMStringOrArrayBuffer {
    const internal = getInternal(instance) orelse return null;
    if (!internal.has_result) return null;
    const result = engine.tracedValue(instance, result_slot) orelse return null;
    // fr's result is a string or an ArrayBuffer (File API 6.2). A string is
    // its copy - the binding frees it, as a DOMString result's - and an
    // ArrayBuffer the hold handed over, released once set
    // (conv.unionReturnIsOwned).
    if (engine.typeOf(instance.ctx, result.value) == .string) {
        defer result.release();
        const text = try engine.convertToDOMString(instance.ctx, result.value, instance.ctx.allocator);
        return .{ .domstring = runtime.DOMString.initOwned(text) };
    }
    return .{ .array_buffer = result.take() };
}

/// Where a reader keeps its result and its error (Blink: FileReader's
/// result is a TraceWrapperV8Reference-backed value, its error_ a Member).
const result_slot: engine.TracedSlot = .{ .name = "result" };
const error_slot: engine.TracedSlot = .{ .name = "error" };

/// The error getter steps are to return this's error.
pub fn get_error(instance: *runtime.Instance) anyerror!?*runtime.Instance {
    const internal = getInternal(instance) orelse return null;
    return internal.error_instance;
}

// The event handler IDL attributes (onload, onprogress, ...) are the
// generated interface's: HTML's getter and setter, in EventTarget's map.

// ============================================================================
// Read methods (§6.2.3)
// ============================================================================

/// "The readAsArrayBuffer(blob) method, when invoked, must initiate a read
/// operation for blob with ArrayBuffer."
pub fn call_readAsArrayBuffer(instance: *runtime.Instance, blob: *runtime.Instance) anyerror!void {
    return readOperation(instance, blob, .array_buffer, null);
}

/// "The readAsBinaryString(blob) method, when invoked, must initiate a read
/// operation for blob with BinaryString."
pub fn call_readAsBinaryString(instance: *runtime.Instance, blob: *runtime.Instance) anyerror!void {
    return readOperation(instance, blob, .binary_string, null);
}

/// "The readAsDataURL(blob) method, when invoked, must initiate a read
/// operation for blob with DataURL."
pub fn call_readAsDataURL(instance: *runtime.Instance, blob: *runtime.Instance) anyerror!void {
    return readOperation(instance, blob, .data_url, null);
}

/// "The readAsText(blob, encoding) method, when invoked, must initiate a
/// read operation for blob with Text and encoding."
pub fn call_readAsText(instance: *runtime.Instance, blob: *runtime.Instance, encoding_name: webidl.Opt(runtime.DOMString)) anyerror!void {
    return readOperation(instance, blob, .text, if (encoding_name.wasPassed()) encoding_name.value.asSlice() else null);
}

/// The abort() method steps.
///
/// Spec: https://w3c.github.io/FileAPI/#dfn-abort
pub fn call_abort(instance: *runtime.Instance) anyerror!void {
    const internal = getInternal(instance) orelse return;
    // 1. If this's state is "empty" or if this's state is "done" set this's
    //    result to null and terminate this algorithm.
    if (internal.state != .loading) {
        internal.setResult(null);
        return;
    }
    // 2. If this's state is "loading" set this's state to "done" and set
    //    this's result to null.
    internal.state = .done;
    internal.setResult(null);
    // 3. If there are any tasks from this on the file reading task source in
    //    an affiliated task queue, then remove those tasks from that task
    //    queue.
    // 4. Terminate the algorithm for the read method being processed.
    if (internal.operation) |op| {
        readEnded(instance, internal);
        op.terminate();
    }
    // 5. Fire a progress event called abort at this.
    fireProgressEvent(instance, "abort");
    // 6. If this's state is not "loading", fire a progress event called
    //    loadend at this.
    if (internal.state != .loading) fireProgressEvent(instance, "loadend");
}

/// fr's "read operation" given `blob`, `read_type` and an optional
/// `encoding_name`, steps 1-10.
///
/// Spec: https://w3c.github.io/FileAPI/#readOperation
fn readOperation(instance: *runtime.Instance, blob: *runtime.Instance, read_type: ReadType, encoding_name: ?[]const u8) anyerror!void {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    // 1. If fr's state is "loading", throw an InvalidStateError DOMException.
    if (internal.state == .loading) return error.InvalidStateError;
    // Where its global's teardown finds the read (`endReadsIn`), until it
    // ends (`readEnded`) - listed before the read starts, so a reader that
    // could not be listed reads nothing; a read that fails to start leaves
    // the list again.
    if (!internal.listed) {
        try instance.ctx.addObject(.file_reader_reads, instance);
        internal.listed = true;
    }
    errdefer if (internal.operation == null) readEnded(instance, internal);

    // 5-9, and 10's reading. "Let stream be the result of calling get stream
    // on blob", read chunk by chunk "in parallel", appending each to bytes.
    // An in-memory Blob's bytes are all there and never change, so they are
    // the one chunk its stream yields, read here (`ReadOperation.create`).
    // A Blob with file parts keeps its data and is read from the queued
    // `.start` task, a chunk per task (abort() before that task runs reads
    // nothing from disk).
    const op = try ReadOperation.create(instance, blob, read_type, encoding_name);

    // 2. Set fr's state to "loading".
    internal.state = .loading;
    // 3. Set fr's result to null.
    internal.setResult(null);
    // 4. Set fr's error to null.
    internal.setError(null, null);

    internal.operation = op;
    if (op.blob_data != null) {
        // File parts: the initial read task reads the first chunk; on
        // success it fires loadstart (step 10.2) and goes on chunk by chunk,
        // on failure it runs step 10.6 (state = done, error = DOMException,
        // fire error, then loadend).
        return op.queue(.start);
    }
    // In memory: the chunk is in hand when the steps go "in parallel", so
    // the tasks the read queues are queued at once, in their order, and the
    // loop's next turn runs them - as before lane blobsrc1 (c2ebe05c1),
    // whose start task left progress and the end for a second turn (lane
    // costfix1, ruling costfix1-2; blob.filereader-memory time 1.051,
    // instructions 1.026 against 417701aad). A queue with no loop runs each
    // step at once: the read is held here until all three are queued, so a
    // loadstart listener's abort() cannot free it under the next.
    op.busy += 1;
    defer {
        op.busy -= 1;
        op.maybeFree();
    }
    // 10.2. The first chunk read - or the end, for an empty blob - queues a
    //       task to fire a progress event called loadstart at fr.
    op.queue(.loadstart);
    // 10.4.3. A chunk read queues a progress event, "if roughly 50ms have
    //         passed since these steps were last invoked" - they never were,
    //         at the first chunk. An empty blob has no chunk, and no progress.
    if (!op.terminated and op.bytes.len > 0) op.queue(.progress);
    // 10.5. The end queues a task to run the rest (`finish`).
    if (!op.terminated) op.queue(.done);
}

/// A read operation in flight: the retained BlobData, the bytes read once the
/// read starts, what "package data" needs, and the tasks it has queued. A
/// FileReader has at most one that abort() can reach; a task of a terminated
/// one does nothing.
/// Step 10.4.3's "roughly 50ms" between two progress events.
const progress_interval_ns: u64 = 50 * std.time.ns_per_ms;

const ReadOperation = struct {
    allocator: std.mem.Allocator,
    reader: *runtime.Instance,
    /// Holds the reader's wrapper while its tasks are to come: script need
    /// not keep the reader to hear its events (`new FileReader()` read and
    /// let go).
    keep: same_object.Pin = .{},
    read_type: ReadType,
    /// A Blob with file parts: its retained BlobData, read from the initial
    /// task (released once read or when the operation is freed). Null for an
    /// in-memory Blob, whose bytes `create` took.
    blob_data: ?*file.BlobData,
    /// "bytes": the blob's - an in-memory Blob's from `create`, a file's
    /// once its chunks are read. Owned.
    bytes: []u8 = &.{},
    /// blob's type, for "package data". Owned.
    blob_type: []u8,
    /// encodingName, for "package data" (Text). Owned.
    encoding_name: ?[]u8,
    /// abort() terminated it, its last task ran, or the reader went: its
    /// tasks do nothing.
    terminated: bool = false,
    /// Tasks queued and not yet run or dropped.
    queued: u32 = 0,
    /// Active runStep calls on the stack: freeing waits until all return so a
    /// reentrant abort() inside a listener cannot free `self` under us.
    busy: u32 = 0,
    /// A Blob with file parts: its chunked read (dom.blob_bytes.ChunkedRead,
    /// a chunk per task - step 10's "in parallel" loop), the bytes appended
    /// so far (step 10.4.2), whether the first chunk is still to come (step
    /// 9, isFirstChunk), and when step 10.4.3 last queued a progress event.
    chunked: ?*blob_bytes.ChunkedRead = null,
    appended: std.ArrayListUnmanaged(u8) = .empty,
    /// A read with the snapshot (readModeFor(.file_reader)): the buffer of
    /// the blob's size the chunks are read straight into (ChunkedRead.
    /// startInto), and how much of it they filled. Owned.
    into: []u8 = &.{},
    reading_into: bool = false,
    got: usize = 0,
    first_chunk: bool = true,
    last_progress_ns: ?u64 = null,

    /// `start`: a file's first chunk (step 10's loop); `loadstart`,
    /// `progress`, `done`: steps 10.2, 10.4.3 and 10.5's tasks.
    const Step = enum { start, loadstart, progress, done };

    fn create(reader: *runtime.Instance, blob: *runtime.Instance, read_type: ReadType, encoding_name: ?[]const u8) !*ReadOperation {
        const allocator = reader.ctx.allocator;
        // The reader is kept for the read's length (lane traceerr1: taken
        // first, so a keep that fails leaves nothing to undo).
        var keep: same_object.Pin = .{};
        try keep.hold(reader);
        errdefer keep.release();
        var blob_type = try interfaces.Blob.get_type(blob);
        defer blob_type.deinit(blob.ctx.allocator);
        const type_copy = try allocator.dupe(u8, blob_type.asSlice());
        errdefer allocator.free(type_copy);
        const encoding_copy: ?[]u8 = if (encoding_name) |e| try allocator.dupe(u8, e) else null;
        errdefer if (encoding_copy) |e| allocator.free(e);
        // An in-memory Blob's bytes, the one chunk its stream yields, are
        // copied now (a Blob without data is no bytes); a Blob with file
        // parts keeps its data for the initial task to read.
        const data = blob_bytes.dataOf(blob);
        const in_memory: ?[]const u8 = if (data) |d| d.memoryBytes() else "";
        const bytes: []u8 = if (in_memory) |b| (if (b.len > 0) try allocator.dupe(u8, b) else &.{}) else &.{};
        errdefer if (bytes.len > 0) allocator.free(bytes);
        const self = try allocator.create(ReadOperation);
        self.* = .{
            .allocator = allocator,
            .reader = reader,
            .read_type = read_type,
            .blob_data = if (in_memory == null) data.?.retain() else null,
            .bytes = bytes,
            .blob_type = type_copy,
            .encoding_name = encoding_copy,
            .keep = keep,
        };
        return self;
    }

    /// Queue a task on the file reading task source to run `step` (File API
    /// 6.2 read operation steps 10.x, "queue a task"): a global task given
    /// the reader's relevant global (runtime.global_tasks), on its realm's
    /// event loop - a window's, or a worker's own (every worker runs its own
    /// loop on its own thread). A removed frame's read is dropped, its result
    /// staying null, as Chrome 157 and Safari 27.0 do (Firefox 161 reads it;
    /// lane queuetask1's probe, 2026-12-04).
    fn queue(self: *ReadOperation, step: Step) void {
        const task = self.allocator.create(Task) catch return;
        task.* = .{ .op = self, .step = step };
        const ctx = self.reader.ctx;
        if (ctx.getOptionalEventLoop() != null) {
            self.queued += 1;
            runtime.global_tasks.queueRealmGlobalTask(ctx, .file_reading, Task.run, task, Task.drop) catch Task.drop(task);
            return;
        }
        // Nowhere to queue it (a bare realm with no event loop - a unit
        // test's): the steps run now, which is better than never. `runStep`
        // owns the final `maybeFree` check; do not touch `self` after it.
        self.allocator.destroy(task);
        self.runStep(step);
    }

    /// abort() step 3-4, the reader going, or the operation's end: its
    /// queued tasks do nothing, and it is freed once none is left.
    fn terminate(self: *ReadOperation) void {
        self.terminated = true;
        self.keep.release();
        self.endChunkedRead();
        self.maybeFree();
    }

    /// The chunked read, if any, hears nothing more of this operation.
    fn endChunkedRead(self: *ReadOperation) void {
        if (self.chunked) |read| {
            self.chunked = null;
            read.cancel();
        }
    }

    fn maybeFree(self: *ReadOperation) void {
        if (!self.terminated or self.queued > 0 or self.busy > 0) return;
        self.endChunkedRead();
        self.appended.deinit(self.allocator);
        if (self.into.len > 0) self.allocator.free(self.into);
        if (self.blob_data) |d| d.deinit();
        if (self.bytes.len > 0) self.allocator.free(self.bytes);
        self.allocator.free(self.blob_type);
        if (self.encoding_name) |e| self.allocator.free(e);
        self.allocator.destroy(self);
    }

    /// A task from the event loop: enter the reader's realm and run `step`,
    /// ending as a task there does. A realm whose tasks are not run any more
    /// - its document was destroyed (HTML "destroy a document" step 7) or its
    /// realm ended - never sees the read finish: the operation ends here, and
    /// with it the hold on the reader's wrapper (Blink: FileReader's
    /// ContextDestroyed terminates it). This call always runs the final
    /// `maybeFree` on exit; callers must not touch `self` after it returns.
    fn runStep(self: *ReadOperation, step: Step) void {
        self.busy += 1;
        defer {
            self.busy -= 1;
            self.maybeFree();
        }
        if (self.terminated) return;
        var run: StepRun = .{ .op = self, .step = step };
        engine.runTaskInRealm(self.reader.ctx, StepRun.steps, &run) catch {
            // The reader - held until here - must not name an operation that
            // is about to be freed.
            if (getInternal(self.reader)) |internal| {
                if (internal.operation == self) readEnded(self.reader, internal);
            }
            self.terminated = true;
            self.keep.release();
        };
    }

    const Task = struct {
        op: *ReadOperation,
        step: Step,

        fn run(context: ?*anyopaque) void {
            const task: *Task = @ptrCast(@alignCast(context.?));
            const op = task.op;
            const step = task.step;
            op.allocator.destroy(task);
            op.queued -= 1;
            op.runStep(step);
        }

        /// A task that will never run: its loop is going, and so is the
        /// reader's realm.
        fn drop(context: ?*anyopaque) void {
            const task: *Task = @ptrCast(@alignCast(context.?));
            const op = task.op;
            op.allocator.destroy(task);
            op.queued -= 1;
            op.maybeFree();
        }
    };

    const StepRun = struct {
        op: *ReadOperation,
        step: Step,

        fn steps(data: ?*anyopaque) void {
            const self: *StepRun = @ptrCast(@alignCast(data.?));
            const op = self.op;
            switch (self.step) {
                .start => op.startAndLoadStart(),
                .loadstart => fireProgressEvent(op.reader, "loadstart"),
                .progress => fireProgressEvent(op.reader, "progress"),
                .done => op.finish(),
            }
        }
    };

    /// The initial task of a Blob with file parts (an in-memory Blob's read
    /// queues its three tasks at once: `readOperation`). Step 10.1-10.6: read
    /// the Blob's bytes; on failure run step 10.6 (error then loadend, no
    /// loadstart); on success fire loadstart (step 10.2) and queue progress
    /// (when non-empty) + done.
    fn startAndLoadStart(self: *ReadOperation) void {
        if (self.blob_data) |data| {
            self.blob_data = null;
            defer data.deinit();
            // A Blob with file parts is read a chunk per task (step 10's
            // loop over "reading a chunk from stream"): loadstart on the
            // first chunk, progress as chunks come, done at the end - the
            // loop runs its other tasks between two chunks (lane blobsrc2,
            // finding 3b). Only when no chunked read can start (a realm
            // with no event loop, or no memory for it) is the whole of it
            // read here, at once.
            if (!data.isMemoryOnly()) {
                const mode = blob_bytes.readModeFor(.file_reader);
                // Read with its snapshot, the blob's bytes are its size: they
                // go straight into a buffer of that size, sized before the
                // first chunk - no chunk copied, no buffer grown (Blink:
                // FileReaderAccumulator::DidStartLoading allocates its
                // ArrayBufferContents of total_bytes up front, and
                // DidReceiveData copies each chunk into its place -
                // third_party/blink/renderer/core/fileapi/
                // file_reader_client.cc, chromium 77bba5f356).
                const into: ?[]u8 = if (mode == .snapshot) blk: {
                    const size = std.math.cast(usize, data.size()) orelse return self.failRead(error.OutOfMemory);
                    break :blk self.allocator.alloc(u8, size) catch return self.failRead(error.OutOfMemory);
                } else null;
                const started = if (into) |buffer|
                    blob_bytes.ChunkedRead.startInto(self.reader.ctx, data, blob_bytes.read_all_chunk, self.chunkedClient(), buffer)
                else
                    blob_bytes.ChunkedRead.start(self.reader.ctx, data, blob_bytes.read_all_chunk, mode, self.chunkedClient());
                if (started catch null) |read| {
                    self.chunked = read;
                    if (into) |buffer| {
                        self.into = buffer;
                        self.reading_into = true;
                    }
                    return read.next();
                }
                if (into) |buffer| self.allocator.free(buffer);
            }
            self.bytes = data.materialize(self.allocator) catch |err| {
                self.failRead(err);
                return;
            };
        }
        // Step 10.2: first chunk fulfilled -> fire loadstart.
        fireProgressEvent(self.reader, "loadstart");
        // A loadstart listener may have called abort() or started a new read.
        if (self.terminated) return;
        // Step 10.4.3: non-empty blob queues progress.
        if (self.bytes.len > 0) self.queue(.progress);
        if (self.terminated) return;
        // Step 10.5: end queues done.
        self.queue(.done);
    }

    fn chunkedClient(self: *ReadOperation) blob_bytes.ChunkedRead.Client {
        return .{ .context = self, .chunk = onChunk, .end = onEnd, .failed = onFailed, .dropped = onDropped };
    }

    /// Step 10.2 for the first chunk, and 10.4: a chunk (in a task of its
    /// own, in the reader's realm).
    fn onChunk(context: *anyopaque, chunk: []const u8) void {
        const self: *ReadOperation = @ptrCast(@alignCast(context));
        self.busy += 1;
        defer {
            self.busy -= 1;
            self.maybeFree();
        }
        if (!self.loadStartOnFirstChunk()) return;
        // 10.4.1-2. Append bs to bytes - read with the snapshot, already in
        // its place in `into`.
        if (self.reading_into) {
            self.got += chunk.len;
        } else self.appended.appendSlice(self.allocator, chunk) catch return self.failRead(error.OutOfMemory);
        // 10.4.3. "If roughly 50ms have passed since these steps were last
        // invoked, queue a task to fire a progress event called progress":
        // at the first chunk (never invoked before), then at most every
        // 50 ms. Chrome and Firefox fire one for a file read in one chunk
        // (lane blobsrc2's probe, 2026-11-29: loadstart, progress, load,
        // loadend).
        const now: u64 = @intCast(@import("platform").monotonicNow().ns);
        if (self.last_progress_ns == null or now -| self.last_progress_ns.? >= progress_interval_ns) {
            self.last_progress_ns = now;
            self.queue(.progress);
            if (self.terminated) return;
        }
        // 10.4.4. The next chunk.
        if (self.chunked) |read| read.next();
    }

    /// Step 10.5: the stream is done - loadstart first when no chunk came
    /// (an empty file), then the task that runs the rest.
    fn onEnd(context: *anyopaque) void {
        const self: *ReadOperation = @ptrCast(@alignCast(context));
        self.busy += 1;
        defer {
            self.busy -= 1;
            self.maybeFree();
        }
        self.endChunkedRead();
        if (!self.loadStartOnFirstChunk()) return;
        if (self.reading_into) {
            // Every byte of the snapshot, or it is not the file it was.
            if (self.got != self.into.len) return self.failRead(error.NotReadableError);
            self.bytes = self.into;
            self.into = &.{};
            self.reading_into = false;
        } else self.bytes = self.appended.toOwnedSlice(self.allocator) catch return self.failRead(error.OutOfMemory);
        self.queue(.done);
    }

    /// Step 10.6: a chunk could not be read.
    fn onFailed(context: *anyopaque, err: file.FileReadError) void {
        const self: *ReadOperation = @ptrCast(@alignCast(context));
        self.busy += 1;
        defer {
            self.busy -= 1;
            self.maybeFree();
        }
        self.endChunkedRead();
        self.failRead(err);
    }

    /// The reader's realm's tasks no longer run: the operation ends here,
    /// with its hold on the reader's wrapper (as `runStep` ends one whose
    /// task cannot run).
    fn onDropped(context: *anyopaque) void {
        const self: *ReadOperation = @ptrCast(@alignCast(context));
        self.endChunkedRead();
        if (getInternal(self.reader)) |internal| {
            if (internal.operation == self) readEnded(self.reader, internal);
        }
        if (!self.terminated) {
            self.terminated = true;
            self.keep.release();
        }
        self.maybeFree();
    }

    /// Step 10.2: the first fulfilled chunk (or the end, for an empty file)
    /// fires loadstart. False when a loadstart listener ended this read
    /// (abort(), or another read).
    fn loadStartOnFirstChunk(self: *ReadOperation) bool {
        if (!self.first_chunk) return !self.terminated;
        self.first_chunk = false;
        fireProgressEvent(self.reader, "loadstart");
        return !self.terminated;
    }

    /// Step 10.6: stream errored - set state to "done", set error to the
    /// DOMException, fire error, then loadend if state is not "loading".
    fn failRead(self: *ReadOperation, err: file.FileReadError) void {
        const reader = self.reader;
        const internal = getInternal(reader) orelse return;
        if (internal.operation == self) readEnded(reader, internal);
        self.terminated = true;
        defer self.keep.release();

        // 10.6.1. Set fr's state to "done".
        internal.state = .done;
        // 10.6.2. Set fr's error to error.
        self.setDOMExceptionError(internal, err);
        // 10.6.3. Fire a progress event called error at fr.
        fireProgressEvent(reader, "error");
        // 10.6.4. If fr's state is not "loading", fire loadend at fr.
        if (internal.state != .loading) fireProgressEvent(reader, "loadend");
    }

    /// Step 10.5: the stream is done - "set fr's state ... and abort this
    /// algorithm".
    fn finish(self: *ReadOperation) void {
        const reader = self.reader;
        const internal = getInternal(reader) orelse return;
        // The algorithm ends here: abort() no longer reaches it, and no task
        // of it is left to run. (The reader's wrapper stays held until this
        // task's steps are over: `terminate` runs after them, in Task.run.)
        if (internal.operation == self) readEnded(reader, internal);
        self.terminated = true;
        defer self.keep.release();

        // 1. Set fr's state to "done".
        internal.state = .done;
        // 2. Let result be the result of package data given bytes, type,
        //    blob's type, and encodingName.
        if (self.packageData()) |result| {
            // 4.1. Set fr's result to result.
            internal.setResult(result);
            // 4.2. Fire a progress event called load at the fr.
            fireProgressEvent(reader, "load");
        } else |_| {
            // 3. If package data threw an exception error: (only failing to
            //    allocate the value can: a NotReadableError, as for a read
            //    that fails)
            // 3.1. Set fr's error to error.
            self.setDOMExceptionError(internal, error.NotReadableError);
            // 3.2. Fire a progress event called error at fr.
            fireProgressEvent(reader, "error");
        }
        // 5. If fr's state is not "loading", fire a progress event called
        //    loadend at the fr. (A load or error listener may have started
        //    another read.)
        if (internal.state != .loading) fireProgressEvent(reader, "loadend");
    }

    fn setDOMExceptionError(self: *ReadOperation, internal: *InternalState, err: file.FileReadError) void {
        const realm = self.reader.ctx;
        const name: []const u8 = switch (err) {
            error.NotFoundError => "NotFoundError",
            error.NotReadableError, error.OutOfMemory => "NotReadableError",
        };
        const message: []const u8 = switch (err) {
            error.NotFoundError => "A requested file or directory could not be found at the time an operation was processed.",
            error.NotReadableError, error.OutOfMemory => "The requested file could not be read, typically due to permission problems that have occurred after a reference to a file was acquired.",
        };
        const exception = engine.createDOMException(realm, name, message) catch return;
        internal.setError(exception, engine.convertToPlatformObject(realm, exception.value));
    }

    /// Blob "package data" given bytes, this's type, blob's type and
    /// encodingName, in the reader's realm. OWNED.
    ///
    /// Spec: https://w3c.github.io/FileAPI/#blob-package-data
    fn packageData(self: *ReadOperation) !engine.Owned {
        const realm = self.reader.ctx;
        // Creating the engine buffer already copies the bytes; do not make
        // an intermediate native copy for the ArrayBuffer arm.
        if (self.read_type == .array_buffer) return engine.createArrayBuffer(realm, self.bytes);
        const result = try file.algorithms.packageData(
            self.allocator,
            self.bytes,
            switch (self.read_type) {
                .array_buffer => invariant.fail(@src(), "an ArrayBuffer read is packaged above"),
                .binary_string => .BinaryString,
                .text => .Text,
                .data_url => .DataURL,
            },
            self.blob_type,
            self.encoding_name,
        );
        defer self.allocator.free(result.string);
        return engine.retainValue(realm, runtime.JSValue.fromStringRef(result.string));
    }
};

/// "Fire a progress event called e" at `reader`: a ProgressEvent that does
/// not bubble and is not cancelable, fired by the user agent (trusted).
/// An event nothing wrapped is freed after; one a listener kept is the
/// wrapper cache's.
fn fireProgressEvent(reader: *runtime.Instance, comptime name: []const u8) void {
    const event = interfaces.ProgressEvent.call_constructor(
        reader.ctx,
        runtime.DOMString.initInterned(name),
        webidl.Opt(dictionaries.ProgressEventInit).notPassed(),
    ) catch return;
    const generation = runtime.SlabAllocator.generationOf(event);
    _ = @import("dom").fire_event.dispatchTrusted(reader, event) catch {};
    event.releaseIfUnwrapped(generation);
}
