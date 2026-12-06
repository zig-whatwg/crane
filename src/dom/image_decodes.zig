//! A Browser's image decodes [ruling imgdecode1-1]: where an image's pixels
//! are decoded, and on which thread.
//!
//! HTML "Decoding images": "the user agent can choose when to perform
//! decoding". The browsers read an image's header when its fetch ends and
//! decode its pixels only when they are needed: a canvas decodes what it
//! draws when it draws it, on its own thread, and img.decode() decodes in
//! parallel - Blink hands it to the compositor (ImageLoader::
//! DispatchDecodeRequestsIfComplete -> ChromeClient::RequestDecode), Gecko
//! to its DecodePool (RasterImage::RequestDecodeForSize -> LaunchDecodingTask
//! -> DecodePool::AsyncRun), WebKit to BitmapImage::decode. Crane gives each
//! Browser one image decode thread, started by the first decode it is
//! asked for and joined at the Browser's end (a pool can follow if a
//! measurement asks for one: [ruling imgdecode1-1]).
//!
//! The thread holds nothing an agent owns. A job carries the encoded
//! resource (an atomic reference: available_images.Encoded), the requester's
//! identity as plain values it never dereferences, a reference to the
//! requester's loop's inbox (runtime.TaskSink) and the global its answer is
//! a task of (runtime.global_tasks.CrossThreadGlobal, captured on the
//! requester's thread). Its memory and the pixels it makes are the
//! Browser's general allocator's, which any thread may use and which
//! outlives every agent and this thread. The answer goes back as a task of
//! the requester's loop: its `run` hands the pixels over on that thread;
//! its `drop` - which may run on any thread, once that loop has ended -
//! frees bytes and gives back atomic references, nothing else (lessons
//! architecture-an-answer-from-another-thread-can-outlive-the-loop-its-
//! owner-waits-on.md and architecture-task-drop-must-relinquish-dependent-
//! owners.md). Whatever the requester holds for the answer - its promises,
//! its keep - stays with the requester, on its own thread, and ends there.
//!
//! A BrowserScope supplement (docs/instances.md rule 2), made on first use
//! and ended with the scope - after every agent, before the heap. Its
//! probe counts, in test builds only, every pixel decode of an image
//! resource the Browser makes, by the thread that ran it.

const std = @import("std");
const builtin = @import("builtin");
const platform = @import("platform");
const runtime = @import("runtime");
const available_images = @import("style/available_images.zig");

const Allocator = std.mem.Allocator;

/// The pixel decodes a test build counts, by thread. Nothing outside one.
pub const Probe = if (builtin.is_test) struct {
    /// Decodes run on an agent's thread - the thread that runs script.
    agent: std.atomic.Value(u32) = .init(0),
    /// Decodes run on the Browser's image decode thread.
    thread: std.atomic.Value(u32) = .init(0),
} else struct {};

comptime {
    // No byte of a probe outside a test build.
    if (!builtin.is_test) std.debug.assert(@sizeOf(Probe) == 0);
}

fn lock(mutex: *std.Io.Mutex) void {
    std.Io.Threaded.mutexLockUncancelable(mutex);
}

fn unlock(mutex: *std.Io.Mutex) void {
    std.Io.Threaded.mutexUnlock(mutex);
}

/// The futex calls' `Io` (runtime.task_sink's and the storage sequence's
/// choice: a futex wait and wake are plain system calls on an address).
fn futexIo() std.Io {
    return std.Io.Threaded.global_single_threaded.io();
}

/// One decode of one encoded image, asked for by an agent's thread, run on
/// the decode thread, answered as a task of the asker's loop.
///
/// Counted: the decode thread's reference (handed to the answer's task when
/// the decode is done), and the asker's, which it keeps to cancel the job
/// (`cancel`) and gives back on its own thread. The last reference frees
/// it, on whichever thread that is.
pub const Job = struct {
    allocator: Allocator,
    refs: std.atomic.Value(u32) = .init(2),
    /// Set by the asker when the answer can no longer matter (its request
    /// changed or went): the thread skips a canceled job's decode.
    canceled: std.atomic.Value(bool) = .init(false),
    encoded: *available_images.Encoded,
    /// The asker's loop's inbox, retained.
    sink: *runtime.TaskSink,
    /// The global the answer is a task of, captured on the asker's thread;
    /// copied, never dereferenced, here (runtime.CrossThreadTask.global).
    global: runtime.global_tasks.CrossThreadGlobal,
    /// The asker's identity and what it waits for: plain values the decode
    /// thread copies and never reads through (the asker's own thread
    /// compares them, `answer`).
    owner: *anyopaque,
    owner_generation: u64,
    request_generation: u64,
    /// Runs on the asker's thread, as the answer's task, while the job is
    /// alive; it may take `result`'s pixels (`takeResult`).
    answer: *const fn (job: *Job) void,
    /// The decode's outcome, once the thread has run it; null for a job
    /// skipped because it was canceled.
    result: ?platform.ImageError!platform.DecodedImage = null,
    next: ?*Job = null,

    pub const Options = struct {
        encoded: *available_images.Encoded,
        sink: *runtime.TaskSink,
        global: runtime.global_tasks.CrossThreadGlobal,
        owner: *anyopaque,
        owner_generation: u64,
        request_generation: u64,
        answer: *const fn (job: *Job) void,
    };

    /// A job with both references, on the asker's thread.
    pub fn create(allocator: Allocator, options: Options) Allocator.Error!*Job {
        const self = try allocator.create(Job);
        self.* = .{
            .allocator = allocator,
            .encoded = options.encoded.retain(),
            .sink = options.sink.retain(),
            .global = options.global,
            .owner = options.owner,
            .owner_generation = options.owner_generation,
            .request_generation = options.request_generation,
            .answer = options.answer,
        };
        return self;
    }

    /// Any thread.
    pub fn release(self: *Job) void {
        if (self.refs.fetchSub(1, .acq_rel) != 1) return;
        if (self.result) |result| if (result) |image| self.allocator.free(image.pixels.slice()) else |_| {};
        self.encoded.release();
        self.sink.release();
        self.allocator.destroy(self);
    }

    /// The asker: the answer no longer matters. Any thread.
    pub fn cancel(self: *Job) void {
        self.canceled.store(true, .release);
    }

    pub fn isCanceled(self: *const Job) bool {
        return self.canceled.load(.acquire);
    }

    /// The answer's task: take the decode's outcome, whose pixels are the
    /// caller's from here (null for a canceled job).
    pub fn takeResult(self: *Job) ?platform.ImageError!platform.DecodedImage {
        const result = self.result;
        self.result = null;
        return result;
    }

    /// The answer's task's steps, on the asker's loop.
    fn deliver(data: ?*anyopaque) void {
        const self: *Job = @ptrCast(@alignCast(data.?));
        defer self.release();
        self.answer(self);
    }

    /// The answer's task will never run (its document is gone, or its loop
    /// ended): ANY thread, so only bytes and atomic references go.
    fn dropDelivery(data: ?*anyopaque) void {
        const self: *Job = @ptrCast(@alignCast(data.?));
        self.release();
    }
};

pub const ImageDecodes = struct {
    allocator: Allocator,
    /// Guards the queue and the state. Never held across a decode.
    mutex: std.Io.Mutex = .init,
    head: ?*Job = null,
    tail: ?*Job = null,
    state: State = .idle,
    /// Bumped by every post and by `stop`: the word the thread waits on.
    work: std.atomic.Value(u32) = .init(0),
    thread: ?platform.Thread = null,
    probe: Probe = .{},

    const State = enum { idle, running, stopping, stopped };

    /// A BrowserScope supplement's init: no thread until the first job.
    pub fn init(allocator: Allocator) ImageDecodes {
        return .{ .allocator = allocator };
    }

    /// With the Browser's scope, after every agent: the thread is joined,
    /// and a job it never reached is dropped.
    pub fn deinit(self: *ImageDecodes) void {
        self.stop();
    }

    /// Queue `job` (the decode thread's reference is the queue's). The
    /// thread starts with the first job. Once stopped, or when the thread
    /// cannot start, the job is answered as never run: its answer's drop
    /// runs here, and false is returned so the asker can decode itself.
    pub fn post(self: *ImageDecodes, job: *Job) bool {
        job.next = null;
        lock(&self.mutex);
        switch (self.state) {
            .running => {},
            .idle => {
                self.state = .running;
                // Quality of service user-initiated: a decode() promise
                // waits for it, as the storage sequence's waits do.
                self.thread = platform.spawnThread(.{ .name = .from("crane-image-decode"), .qos = .user_initiated }, threadMain, self) catch {
                    self.state = .idle;
                    unlock(&self.mutex);
                    job.release();
                    return false;
                };
            },
            .stopping, .stopped => {
                unlock(&self.mutex);
                job.release();
                return false;
            },
        }
        if (self.tail) |tail| tail.next = job else self.head = job;
        self.tail = job;
        unlock(&self.mutex);
        _ = self.work.fetchAdd(1, .release);
        futexIo().futexWake(u32, &self.work.raw, 1);
        return true;
    }

    /// The Browser's end: the thread finishes the decode it is running,
    /// drops what is still queued, and is joined; a post from here on is
    /// refused. Stopping twice, or with no thread, does nothing more.
    fn stop(self: *ImageDecodes) void {
        lock(&self.mutex);
        const was = self.state;
        self.state = .stopping;
        unlock(&self.mutex);
        if (was == .running) {
            _ = self.work.fetchAdd(1, .release);
            futexIo().futexWake(u32, &self.work.raw, 1);
            platform.joinThread(self.thread.?);
            self.thread = null;
        }
        // Jobs the thread never reached: their answers never come.
        lock(&self.mutex);
        var job = self.head;
        self.head = null;
        self.tail = null;
        self.state = .stopped;
        unlock(&self.mutex);
        while (job) |dropped| {
            job = dropped.next;
            dropped.release();
        }
    }

    /// Under the lock: the queue's first job, taken off it.
    fn pop(self: *ImageDecodes) ?*Job {
        const job = self.head orelse return null;
        self.head = job.next;
        if (self.head == null) self.tail = null;
        job.next = null;
        return job;
    }

    /// The thread: each job in turn, in the order posted; once stopping,
    /// the end (`stop` drops what is left).
    fn threadMain(context: ?*anyopaque) callconv(.c) void {
        const self: *ImageDecodes = @ptrCast(@alignCast(context.?));
        while (true) {
            // The word before the look: a post after it has bumped it.
            const seen = self.work.load(.acquire);
            lock(&self.mutex);
            const stopping = self.state != .running;
            const job = if (stopping) null else self.pop();
            unlock(&self.mutex);
            if (stopping) return;
            if (job) |next| {
                self.run(next);
                continue;
            }
            futexIo().futexWaitTimeout(u32, &self.work.raw, seen, .none) catch {};
        }
    }

    /// Decode `job`'s image unless it was canceled, and post the answer to
    /// its asker's loop - which takes the thread's reference, and drops it
    /// here when that loop has ended (TaskSink.post).
    fn run(self: *ImageDecodes, job: *Job) void {
        if (!job.isCanceled()) {
            job.result = job.encoded.decode(job.allocator);
            if (comptime builtin.is_test) _ = self.probe.thread.fetchAdd(1, .monotonic);
        }
        _ = job.sink.post(.{
            .run = Job.deliver,
            .drop = Job.dropDelivery,
            .data = job,
            // decode() step 2.3: "queue a global task on the DOM
            // manipulation task source with global".
            .source = .dom_manipulation,
            .global = job.global.global,
            .global_generation = job.global.generation,
        });
    }
};

/// The image decodes of `scope`'s Browser, made on first use; null when no
/// memory is left to make them.
pub fn of(scope: *runtime.BrowserScope) ?*ImageDecodes {
    return scope.of(ImageDecodes) catch null;
}

/// Count a pixel decode run on an agent's thread (test builds only).
pub fn noteAgentDecode(scope: *runtime.BrowserScope) void {
    if (comptime !builtin.is_test) return;
    const decodes = of(scope) orelse return;
    _ = decodes.probe.agent.fetchAdd(1, .monotonic);
}
