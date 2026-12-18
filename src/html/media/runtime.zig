//! Runtime plumbing shared by the media and track owners. No implementation
//! module is named here; algorithms and state remain with their owners.
const std = @import("std");
const invariant = @import("invariant");
const runtime = @import("runtime");
const engine = @import("engine");
const interfaces = @import("interfaces");
const dom = @import("dom");
const fetch = @import("fetch");
const webidl = @import("webidl");
const dictionaries = @import("dictionaries");
const core = @import("html_core");
const requests = @import("../script_request.zig");
pub const Registry = core.media.Registry(*anyopaque, *anyopaque);

/// The element's decoding, through its Browser's platform (`media_decoding`):
/// canPlayType's answer and a decoder per resource fetch.
pub const decoding = @import("decoding.zig");

/// The one registry lookup: the relevant realm's agent, never thread-local state.
pub fn liveRegistry(ctx: runtime.Context) ?*Registry {
    const host: *core.agent_host.AgentHost = @import("dom").agent_hosts.ofOwnAgent(ctx) orelse return null;
    return &host.media_elements;
}
pub fn globalOf(ctx: runtime.Context) ?*runtime.Instance {
    const realm = ctx.getRealm() orelse return null;
    return @ptrCast(@alignCast(realm.global_object orelse return null));
}
pub fn isMedia(instance: *runtime.Instance) bool {
    return std.mem.eql(u8, instance.vtable.name, "HTMLAudioElement") or std.mem.eql(u8, instance.vtable.name, "HTMLVideoElement") or std.mem.eql(u8, instance.vtable.name, "HTMLMediaElement");
}
pub fn documentOf(instance: *runtime.Instance) ?*runtime.Instance {
    return interfaces.Node.get_ownerDocument(instance) catch null;
}
/// Whether `instance`'s node document has a browsing context (a window, as
/// `defaultView` answers). A media or track element in one that has none - a
/// template's contents, the inert document of a sanitizing fragment parse,
/// DOMParser's - fetches nothing: its load fails instead. The HTML text sets
/// no such condition; it is every engine's - Blink's
/// HTMLMediaElement::LoadResource fails with "Resource load failure:
/// document has no frame" before it fetches, Gecko's media loads refuse a
/// document that is loaded as data, and WebKit's loaders need a frame - and
/// "set and filter HTML" relies on it: a media element the sanitizer removes
/// must have requested nothing.
pub fn hasBrowsingContext(instance: *runtime.Instance) bool {
    const document = documentOf(instance) orelse return false;
    return (interfaces.Document.get_defaultView(document) catch null) != null;
}
/// HTML 4.8.11 "queue a media element task": "queue an element task on the
/// media element event task source given the element" (and the text track
/// tasks of 4.8.11.11.3) - dom.element_tasks, named by the element's node
/// document's global ([ruling queuetask1-3], [ruling queuetask1-6]). These
/// tasks also settle play() promises: for a media element adopted into a
/// frame that is then removed, the browsers' answer is UNVERIFIED - without
/// user activation play() rejects at once, with no task (Chrome 157 and
/// Firefox 161: NotAllowedError; Safari 27.0 settles nothing), and resolving
/// one needs a decoder, which the probe's hosts do not reach (lane
/// queuetask1, 2026-12-04).
pub fn queueTask(instance: *runtime.Instance, source: runtime.EventLoopTask.Source, callback: *const fn (?*anyopaque) void, context: *anyopaque, drop: *const fn (?*anyopaque) void) !void {
    dom.element_tasks.queueElementTask(instance, source, callback, context, drop) catch return error.NotSupported;
}

/// A fully initialized event, made BEFORE it is queued, with its target held
/// through dispatch and its microtask checkpoint. Exactly one release on run/drop.
pub const Event = struct {
    event: *runtime.Instance,
    target: *runtime.Instance,
    event_hold: engine.Owned,
    target_hold: engine.Owned,
    /// A node target's counted reference beside `target_hold` (refcount
    /// step 5d; chainless, as the event moves by value).
    target_ref: dom.node_holds.CountedRef = .{},
    pub fn init(target: *runtime.Instance, name: []const u8) !Event {
        const event = try interfaces.Event.call_constructor(target.ctx, runtime.DOMString.initInterned(name), webidl.Opt(dictionaries.EventInit).notPassed());
        return take(target, event);
    }
    /// TrackEventInit's `track` member: (VideoTrack or AudioTrack or
    /// TextTrack), the member the child implements (dom.union_values).
    const TrackMember = @typeInfo(@FieldType(@import("dictionaries").TrackEventInit, "track")).optional.child;
    pub fn track(target: *runtime.Instance, name: []const u8, child: *runtime.Instance) !Event {
        const event = try interfaces.TrackEvent.call_constructor(target.ctx, .initInterned(name), .passed(.{ .base = .{}, .track = @import("dom").union_values.ofInstance(TrackMember, child) }));
        return take(target, event);
    }
    fn take(target: *runtime.Instance, event: *runtime.Instance) !Event {
        const generation = runtime.SlabAllocator.generationOf(event);
        errdefer event.releaseIfUnwrapped(generation);
        const event_hold = try engine.retainValue(target.ctx, .{ .instance = event });
        errdefer event_hold.release();
        const target_hold = try engine.retainValue(target.ctx, .{ .instance = target });
        var made: Event = .{ .event = event, .target = target, .event_hold = event_hold, .target_hold = target_hold };
        made.target_ref.take(target, dom.instance_bridge.getNodeBase(target));
        return made;
    }
    pub fn dispatch(self: Event) void {
        _ = dom.fire_event.dispatchTrusted(self.target, self.event) catch {};
    }
    pub fn deinit(self: Event) void {
        var target_ref = self.target_ref;
        target_ref.release(self.target);
        self.event_hold.release();
        self.target_hold.release();
    }
};

/// HTML's potential-CORS request with the node document's policies and realm.
pub fn requestFor(instance: *runtime.Instance, url: []const u8, destination: fetch.internal.Destination, cors: requests.CorsSetting) !*fetch.internal.InternalRequest {
    const request = try fetch.internal.InternalRequest.init(instance.ctx.allocator, url);
    errdefer request.deinit();
    requests.createPotentialCorsRequest(request, destination, cors);
    // Track processing step 10.1 sets the same-origin fallback flag.
    if (destination == .track and cors == .no_cors) request.mode = .same_origin;
    // whatwg/html#12914 (with whatwg/fetch#1755): a media element's first
    // request for a resource has the no-cors media request state "initial"
    // - what the opaque-response-safelist check reads (fetch.algorithms.orb,
    // steps 8 and 10). Crane's media element makes no range requests after
    // it, so none is "subsequent" (GH #576).
    if (destination == .audio or destination == .video) request.no_cors_media_request_state = .initial;
    request.initiator_type = switch (destination) {
        .audio => .audio,
        .video => .video,
        .track => .track,
        else => invariant.fail(@src(), "a media resource is audio, video or a track"),
    };
    const doc = documentOf(instance);
    try requests.populateRequestFromClient(request, if (doc) |d| d.ctx else instance.ctx);
    return request;
}

/// An incremental fetch whose producer callbacks only schedule the owner's task.
/// The owner stops it before destruction and retains itself while fetching/tasks
/// are pending. All returned slices are borrowed until next() or stop().
pub const Resource = struct {
    allocator: std.mem.Allocator,
    ctx: runtime.Context,
    owner: *anyopaque,
    notify: *const fn (*anyopaque) void,
    active: ?*fetch.algorithms.AsyncFetch = null,
    outcome: ?(fetch.algorithms.FetchError!fetch.algorithms.FetchResult) = null,
    response: ?fetch.algorithms.FetchResult = null,
    pipe: ?*fetch.internal.BodyPipe = null,
    chunk: ?[]u8 = null,
    chunk_allocator: ?std.mem.Allocator = null,
    sent_buffer: bool = false,
    ended: bool = false,
    gone: bool = false,
    pub const Piece = union(enum) { headers: *fetch.internal.InternalResponse, bytes: []const u8, eof, failed };
    pub fn start(self: *Resource, request: *fetch.internal.InternalRequest) !void {
        self.stop();
        self.ended = false;
        self.gone = false;
        self.sent_buffer = false;
        // startStreaming owns request even when it returns an error.
        self.active = try fetch.algorithms.AsyncFetch.startStreaming(self.allocator, request, .{}, dom.agent_fetches.of(self.ctx), .{ .context = self, .done = fetched, .alive = alive, .gone = realmGone, .finished = finished });
    }
    fn alive(context: *anyopaque) bool {
        const self: *Resource = @ptrCast(@alignCast(context));
        return self.ctx.hasEngine() and !self.ended;
    }
    fn realmGone(context: *anyopaque) void {
        const self: *Resource = @ptrCast(@alignCast(context));
        self.active = null;
        self.gone = true;
        self.notify(self.owner);
    }
    fn finished(context: *anyopaque) void {
        const self: *Resource = @ptrCast(@alignCast(context));
        self.active = null;
    }
    fn fetched(context: *anyopaque, outcome: fetch.algorithms.FetchError!fetch.algorithms.FetchResult) void {
        const self: *Resource = @ptrCast(@alignCast(context));
        self.outcome = outcome;
        self.notify(self.owner);
    }
    fn bytesReady(context: *anyopaque) void {
        const self: *Resource = @ptrCast(@alignCast(context));
        self.notify(self.owner);
    }
    pub fn next(self: *Resource) !?Piece {
        if (self.chunk) |bytes| self.chunk_allocator.?.free(bytes);
        self.chunk = null;
        if (self.ended) return null;
        if (self.gone) {
            self.ended = true;
            return .failed;
        }
        if (self.outcome) |outcome| {
            self.outcome = null;
            self.response = outcome catch {
                self.ended = true;
                return .failed;
            };
            const response = self.response.?.response;
            if (response.body) |body| if (body.pipe) |pipe| {
                self.pipe = pipe;
                pipe.consumer = .{ .context = self, .notify = bytesReady };
            };
            return .{ .headers = response };
        }
        if (self.pipe) |pipe| {
            if (pipe.hasBytes()) {
                const bytes = try pipe.take();
                self.chunk = bytes;
                self.chunk_allocator = pipe.allocator;
                return .{ .bytes = bytes };
            }
            switch (pipe.state) {
                .open => return null,
                .closed => {
                    self.ended = true;
                    return .eof;
                },
                .errored => {
                    self.ended = true;
                    return .failed;
                },
            }
        }
        if (self.response) |response| {
            if (!self.sent_buffer) {
                self.sent_buffer = true;
                if (response.response.body) |body| return .{ .bytes = body.getBytes() };
            }
            self.ended = true;
            return .eof;
        }
        return null;
    }
    pub fn stop(self: *Resource) void {
        if (self.pipe) |pipe| pipe.consumer = null;
        self.pipe = null;
        if (self.active) |active| {
            self.active = null;
            active.terminate();
        }
        if (self.outcome) |outcome| {
            self.outcome = null;
            if (outcome) |value| {
                var result = value;
                result.deinit();
            } else |_| {}
        }
        if (self.response) |*result| result.deinit();
        self.response = null;
        if (self.chunk) |bytes| self.chunk_allocator.?.free(bytes);
        self.chunk = null;
        self.ended = true;
    }
};

/// Pending activity belongs to an element, not to its realm's global. The
/// native owner record outlives forced instance teardown until every task and
/// stable-state continuation has completed or dropped.
pub const Activity = struct {
    allocator: std.mem.Allocator,
    instance: ?*runtime.Instance,
    owner: *anyopaque,
    run: *const fn (*anyopaque, *Task) void,
    abort: *const fn (*anyopaque) void,
    free: *const fn (*anyopaque) void,
    /// The task source of a task of kind `kind`: the owner's steps name it
    /// (a media element's queue media element tasks; a track element's
    /// queue on the DOM manipulation and networking task sources).
    source_of: *const fn (kind: u16) runtime.EventLoopTask.Source,
    head: ?*Task = null,
    tail: ?*Task = null,
    microtasks: std.ArrayList(*StableContinuation) = .empty,
    running_stable: usize = 0,
    fetching: bool = false,
    /// Potentially playing: "Media elements must not stop playing just because
    /// all references to them have been removed" (HTML 4.8.11.20) - the clock
    /// keeps the element while it plays.
    playing: bool = false,
    /// The element's one keep (engine.keepPlatformObjectAlive), taken when
    /// its activity begins and released when it ends: the keep is counted,
    /// so a keep per `sync` would hold the element until its realm ended.
    kept_alive: bool = false,
    /// The activity's counted reference on its element, taken and ended
    /// with the keep: refcount step 5d's GCReachableRef in shadow mode - the
    /// keep (the old net, until step 9) plus this (WebKit's ActiveDOMObject
    /// pending activity holds a `Ref` to its object).
    activity_ref: dom.node_holds.CountedRef = .{},

    pub fn sync(self: *Activity) void {
        const instance = self.instance orelse return;
        const active = self.fetching or self.playing or self.head != null or self.microtasks.items.len != 0 or self.running_stable != 0;
        if (active == self.kept_alive) return;
        if (active) {
            // A keep the engine could not record is not taken (lane
            // traceerr1): `kept_alive` stays false, and the next sync tries
            // again.
            engine.keepPlatformObjectAliveChecked(instance) catch return;
            self.kept_alive = true;
            self.activity_ref.take(instance, dom.instance_bridge.getNodeBase(instance));
        } else {
            self.kept_alive = false;
            engine.releasePlatformObject(instance);
            self.activity_ref.release(instance);
        }
    }
    /// HTML await-a-stable-state steps 1–2: enqueue one synchronous section.
    /// The fulfilled reaction uses the engine's FIFO microtask queue and its
    /// drop contract also releases the continuation if the realm ends.
    pub fn stable(self: *Activity, generation: u64, callback: *const fn (*anyopaque, u64) void) !void {
        const instance = self.instance orelse return error.InvalidStateError;
        const realm = instance.ctx;
        const continuation = try self.allocator.create(StableContinuation);
        continuation.* = .{
            .activity = self,
            .realm = realm,
            .instance_generation = runtime.SlabAllocator.generationOf(instance),
            .generation = generation,
            .callback = callback,
        };
        errdefer self.allocator.destroy(continuation);
        try self.microtasks.append(self.allocator, continuation);
        self.sync();
        errdefer {
            continuation.unlink();
            self.sync();
        }
        try engine.queueRealmMicrotask(realm, &StableContinuation.steps, continuation);
    }
    /// Whether this resource selection already has a pending stable section.
    pub fn hasStable(self: *const Activity, generation: u64) bool {
        for (self.microtasks.items) |continuation| if (continuation.generation == generation) return true;
        return false;
    }
    /// Whether a pending stable section of `generation` runs `callback` - so
    /// another algorithm's (a seek's, a currentTime read's) is not mistaken
    /// for resource selection's.
    pub fn hasStableFor(self: *const Activity, generation: u64, callback: *const fn (*anyopaque, u64) void) bool {
        for (self.microtasks.items) |continuation| if (continuation.generation == generation and continuation.callback == callback) return true;
        return false;
    }
    pub fn queue(self: *Activity, kind: u16, generation: u64, target: ?*runtime.Instance, name: ?[]const u8) !void {
        const instance = self.instance orelse return error.InvalidStateError;
        const event = if (name) |event_name| try Event.init(target orelse instance, event_name) else null;
        return self.queuePrepared(kind, generation, event, null, null, true);
    }
    pub fn queueIndependent(self: *Activity, kind: u16, target: ?*runtime.Instance, name: ?[]const u8) !void {
        const instance = self.instance orelse return error.InvalidStateError;
        const event = if (name) |event_name| try Event.init(target orelse instance, event_name) else null;
        return self.queuePrepared(kind, 0, event, null, null, false);
    }
    pub fn queueTrack(self: *Activity, kind: u16, generation: u64, target: *runtime.Instance, name: []const u8, track: *runtime.Instance) !void {
        return self.queuePrepared(kind, generation, try Event.track(target, name, track), null, null, false);
    }
    pub fn queuePlay(self: *Activity, kind: u16, generation: u64, name: []const u8, promises: *std.ArrayList(engine.PromiseCapability), rejection: []const u8) !void {
        const instance = self.instance orelse return error.InvalidStateError;
        return self.queuePrepared(kind, generation, try Event.init(instance, name), promises, rejection, true);
    }
    /// A task that resolves the promises it takes (notify about playing, or
    /// play() while already playing): `name`, if any, is its event.
    pub fn queueResolve(self: *Activity, kind: u16, generation: u64, name: ?[]const u8, promises: *std.ArrayList(engine.PromiseCapability)) !void {
        const instance = self.instance orelse return error.InvalidStateError;
        const event = if (name) |event_name| try Event.init(instance, event_name) else null;
        return self.queuePrepared(kind, generation, event, promises, null, true);
    }
    fn queuePrepared(self: *Activity, kind: u16, generation: u64, event: ?Event, promises: ?*std.ArrayList(engine.PromiseCapability), rejection: ?[]const u8, resource_bound: bool) !void {
        errdefer if (event) |value| value.deinit();
        const instance = self.instance orelse return error.InvalidStateError;
        // Check before moving promises: this call may synchronously DROP an
        // enqueued task on allocation failure, so callers never get its pointer.
        _ = instance.ctx.getOptionalEventLoop() orelse return error.NotSupported;
        const task = try self.allocator.create(Task);
        task.* = .{ .activity = self, .kind = kind, .generation = generation, .event = event, .previous = self.tail, .rejection = rejection, .resource_bound = resource_bound };
        if (promises) |pending| {
            task.promises = pending.*;
            pending.* = .empty;
        }
        if (self.tail) |tail| tail.next = task else self.head = task;
        self.tail = task;
        self.sync();
        queueTask(instance, self.source_of(kind), Task.run, task, Task.drop) catch |err| invariant.unexpected(err, @src());
    }
    /// Load algorithm steps 3–5: immediately settle promises from queued tasks
    /// in their original order - resolving those a task would resolve,
    /// rejecting those it would reject - then discard the tasks' remaining
    /// behavior.
    pub fn discardTasks(self: *Activity, settle: bool) void {
        var cursor = self.head;
        while (cursor) |task| : (cursor = task.next) {
            if (settle and !task.resource_bound) continue;
            if (settle) {
                if (task.rejection) |name| task.rejectPromises(name) else if (task.promises.items.len != 0) task.resolvePromises();
            }
            task.cancelled = true;
        }
    }
    /// Queued tasks and continuations retain the owner after its element ends.
    pub fn detach(self: *Activity) void {
        const instance = self.instance;
        self.instance = null;
        if (instance) |object| if (self.kept_alive) {
            engine.releasePlatformObject(object);
            self.activity_ref.release(object);
        };
        self.kept_alive = false;
        self.activity_ref = .{};
    }
    pub fn maybeFree(self: *Activity) void {
        if (self.instance == null and self.head == null and self.microtasks.items.len == 0 and self.running_stable == 0) self.free(self.owner);
    }
};

/// Independently owned identity for a queued stable section. An element's slab
/// slot may be reused while this record remains in the engine's queue.
const StableContinuation = struct {
    activity: *Activity,
    realm: runtime.Context,
    instance_generation: u64,
    generation: u64,
    callback: *const fn (*anyopaque, u64) void,

    const steps: engine.PromiseReactionSteps = .{ .fulfilled = fulfilled, .dropped = dropped };

    fn unlink(self: *StableContinuation) void {
        for (self.activity.microtasks.items, 0..) |entry, index| {
            if (entry == self) {
                _ = self.activity.microtasks.orderedRemove(index);
                return;
            }
        }
        invariant.fail(@src(), "a linked continuation is on its activity's microtask list");
    }

    fn alive(self: *const StableContinuation) bool {
        const instance = self.activity.instance orelse return false;
        return self.realm.hasEngine() and
            runtime.SlabAllocator.generationOf(instance) == self.instance_generation and
            !runtime.instance_lifecycle.isCleanupStarted(instance);
    }

    fn begin(self: *StableContinuation) void {
        self.activity.running_stable += 1;
        self.unlink();
    }

    fn finish(self: *StableContinuation) void {
        // Owner code may have retired the realm. Nothing after it returns
        // may read the captured realm or element; the Activity alone survives.
        const activity = self.activity;
        activity.allocator.destroy(self);
        activity.running_stable -= 1;
        activity.sync();
        activity.maybeFree();
    }

    fn fulfilled(data: ?*anyopaque, _: runtime.JSValue) void {
        const self: *StableContinuation = @ptrCast(@alignCast(data.?));
        self.begin();
        defer self.finish();
        if (!self.alive()) return;
        // Promise reactions enter their registered realm. A second realm scope
        // would itself outlive forced retirement from inside the callback.
        self.callback(self.activity.owner, self.generation);
    }

    fn dropped(data: ?*anyopaque) void {
        const self: *StableContinuation = @ptrCast(@alignCast(data.?));
        self.begin();
        defer self.finish();
        if (self.alive()) self.activity.abort(self.activity.owner);
    }
};

pub const Task = struct {
    activity: *Activity,
    kind: u16,
    generation: u64,
    previous: ?*Task = null,
    next: ?*Task = null,
    cancelled: bool = false,
    resource_bound: bool = true,
    event: ?Event = null,
    promises: std.ArrayList(engine.PromiseCapability) = .empty,
    rejection: ?[]const u8 = null,

    pub fn rejectPromises(self: *Task, name: []const u8) void {
        if (self.promises.items.len == 0) return;
        if (self.activity.instance) |instance| {
            if (engine.createDOMException(instance.ctx, name, "")) |exception| {
                defer exception.release();
                for (self.promises.items) |*promise| engine.rejectPromise(promise, exception.value) catch {};
            } else |_| {}
        }
        self.releasePromises();
    }
    /// Resolve pending play promises: each with undefined.
    pub fn resolvePromises(self: *Task) void {
        if (self.promises.items.len == 0) return;
        if (self.activity.instance != null) {
            for (self.promises.items) |*promise| engine.resolvePromise(promise, .undefined) catch {};
        }
        self.releasePromises();
    }
    fn releasePromises(self: *Task) void {
        for (self.promises.items) |*promise| engine.releasePromiseCapability(promise);
        self.promises.deinit(self.activity.allocator);
        self.promises = .empty;
    }
    fn run(context: ?*anyopaque) void {
        const self: *Task = @ptrCast(@alignCast(context.?));
        defer self.finish();
        const instance = self.activity.instance orelse return;
        if (self.cancelled) return;
        engine.runTaskInRealm(instance.ctx, steps, self) catch self.activity.abort(self.activity.owner);
    }
    fn steps(context: ?*anyopaque) void {
        const self: *Task = @ptrCast(@alignCast(context.?));
        if (self.cancelled or self.activity.instance == null) return;
        self.activity.run(self.activity.owner, self);
    }
    fn drop(context: ?*anyopaque) void {
        const self: *Task = @ptrCast(@alignCast(context.?));
        self.activity.abort(self.activity.owner);
        self.finish();
    }
    fn unlink(self: *Task) void {
        if (self.previous) |previous| previous.next = self.next else self.activity.head = self.next;
        if (self.next) |next| next.previous = self.previous else self.activity.tail = self.previous;
    }
    fn finish(self: *Task) void {
        const activity = self.activity;
        if (self.event) |event| event.deinit();
        self.releasePromises();
        self.unlink();
        activity.allocator.destroy(self);
        activity.sync();
        activity.maybeFree();
    }
};
