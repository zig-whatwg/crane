//! HTML media loading and resource selection. The platform decodes
//! (`media_decoding`, html.media_runtime.decoding); without it support is
//! empty. Every asynchronous continuation is fenced by its load ID.
const std = @import("std");
const invariant = @import("invariant");
const runtime = @import("runtime");
const engine = @import("engine");
const interfaces = @import("interfaces");
const typedefs = @import("typedefs");
const enums = @import("enums");
const webidl = @import("webidl");
const dom = @import("dom");
const html = @import("html");
const common = html.media_runtime;
const LoadState = @import("html_core").media.LoadState;
/// Decoding through the Browser's platform (`media_decoding`).
const backend = common.decoding;
const same_object = @import("dom").same_object;
const clock = @import("clock");
const hooks = dom.media_elements;
pub const State = interfaces.HTMLMediaElement.State;
const Kind = enum(u16) { event, failure, read, next_source, release_delay, pause, track_event, select_tracks, track_change, progress_tick, stalled, fatal_network, fatal_decode, playing, resolve_play, reached_end, select, deferred_release };
/// The task source of a media element's task of kind `kind`: HTML queues
/// every one as a media element task - "queue a media element task", the
/// media element event task source (4.8.11.1) - except `select`, the
/// continuation of resource selection after "await a stable state", which no
/// spec step queues (HTML runs it as a synchronous section in a microtask;
/// Crane continues it in a task of its own).
fn taskSource(kind: u16) runtime.EventLoopTask.Source {
    return if (kind == @backingInt(Kind.select)) .internal else .media_element_event;
}
/// "time marches on" fires timeupdate every 15 to 250ms of normal playback
/// (4.8.11.8 step 6); Chromium and Gecko both use 250ms.
const timeupdate_interval_ms: u64 = 250;

/// A block of the Browser's runtime arena (`arena`), registered in the
/// Browser's side table while its element lives: queued tasks may hold it
/// past its element's deinit (`common.Activity`), so the registry does not
/// own the block - `freeOwner` returns it, when the last of them lets go.
/// An element removed from its tree while script held no wrapper of it is
/// an orphan nothing deinits; its state is freed by the sweep at its
/// Browser's end (`sweepRemaining`). A block of its own had no exit then,
/// and leaked once per orphaned audio or video (lane orphanleak,
/// crane/cl-orphan-media.html).
pub const InternalState = struct {
    /// The arena the block came from: its element's Browser's.
    arena: *runtime.ArenaAllocator,
    activity: common.Activity,
    resource: common.Resource,
    load: LoadState,
    src_url: ?[]const u8 = null,
    src_object: ?typedefs.MediaProvider = null,
    object_edge: same_object.Traced = .{ .slot = .{ .name = "srcObject" } },
    error_object: ?*runtime.Instance = null,
    error_edge: same_object.Traced = .{ .slot = .{ .name = "error" } },
    before: ?same_object.Link = null,
    after: ?same_object.Link = null,
    candidate: ?same_object.Link = null,
    decoder: ?backend.Decoder = null,
    pending_play: std.ArrayList(engine.PromiseCapability) = .empty,
    read_queued: bool = false,
    volume: f64 = 1,
    muted: ?bool = null,
    preserves_pitch: bool = true,
    delay_document: ?same_object.Link = null,
    progress: @import("html_core").media.Progress = .{},
    progress_timer: @import("html_core").media.Deadline(runtime.TimerInterface) = .{},
    stall_timer: @import("html_core").media.Deadline(runtime.TimerInterface) = .{},
    text_tracks: ?*runtime.Instance = null,
    tracks_keep: same_object.KeptChild = .{},
    tracks: @import("html_core").media.track_selection.State = .{},
    fetch_document: ?same_object.Link = null,
    document_abort_pending: ?u64 = null,
    /// The media timeline's clock while potentially playing: the monotonic
    /// time the current playback position was last advanced to, and the
    /// timer that runs "time marches on". Crane plays nothing out loud; the
    /// platform's decoder holds the data, and the position moves on this clock.
    clock_anchor: ?i128 = null,
    clock_timer: @import("html_core").media.Deadline(runtime.TimerInterface) = .{},
    /// The official playback position was set from the clock in this task;
    /// a stable state clears it (4.8.11.8: "Any time the user agent provides a
    /// stable state, the official playback position must be set to the
    /// current playback position").
    official_fresh: bool = false,
    /// The video's natural size (HTML 4.8.8): the size of the frame at the
    /// current playback position, as the platform's decoder reports it; 0x0 for
    /// a resource with no video.
    video_size: backend.VideoSize = .{ .width = 0, .height = 0 },
    /// The list of newly introduced cues (HTML 4.8.11.8): cues added to a
    /// track of this element, or in a track that joined it, since time
    /// marches on last ran.
    newly_introduced: std.ArrayListUnmanaged(same_object.Link) = .empty,
    /// The current playback position when time marches on last ran (null:
    /// it never ran).
    cues_last_time: ?f64 = null,
    /// HTML 2.5.7: the element's lazy load resumption steps are set - its
    /// resource selection is deferred at step 12 (LoadState.deferLazy) until
    /// the lazy load intersection observer, the loading attribute turning
    /// Eager, or play() invokes them (`resumeLazyLoad`).
    lazy_pending: bool = false,
    /// This load's deferral was resumed: its selection runs on without the
    /// lazy check, until the next load algorithm (Blink's kFullMedia, reset
    /// by InvokeLoadAlgorithm).
    lazy_resumed: bool = false,
    /// The preload attribute's none keyword no longer defers this element's
    /// fetches (`defersFetch`): play() or an explicit load() asked for the
    /// resource, until a new src starts a load the page did not ask for -
    /// Blink's ignore_preload_none_, set by load() and play(), cleared when
    /// the src attribute changes.
    ignore_preload_none: bool = false,
    /// While the fetch is deferred (LoadState.fetch_deferred): substep
    /// 1.3's task has run (`Kind.deferred_release`) - substep 1.4 "wait for
    /// the task to be run" is over - and a request for the resource
    /// (`askForResource`) that came before it, which the task then honours
    /// (Blink's kExecuteOnStopDelayingLoadEventTask). Set by each deferral.
    deferred_released: bool = false,
    deferred_asked: bool = false,

    fn queue(self: *InternalState, kind: Kind, target: ?*runtime.Instance, name: ?[]const u8) !void {
        return self.activity.queue(@backingInt(kind), self.load.generation, target, name);
    }
    fn event(self: *InternalState, name: []const u8) !void {
        _ = try self.queue(.event, null, name);
    }
    /// Stop fetching and drop the resource's decoder.
    fn endFetch(self: *InternalState) void {
        self.stopFetch();
        if (self.decoder) |*decoder| decoder.deinit();
        self.decoder = null;
    }
    /// Stop fetching. A resource fetched to its end keeps its decoder: it
    /// holds the media data, and playback asks it about positions (the
    /// size of the frame at each, videoSizeAt) until the next load,
    /// a failure, or teardown drops it (endFetch).
    fn stopFetch(self: *InternalState) void {
        self.document_abort_pending = null;
        self.progress_timer.cancel();
        self.stall_timer.cancel();
        self.progress.reset();
        self.resource.stop();
        self.activity.fetching = false;
        self.read_queued = false;
    }
    fn syncDelay(self: *InternalState) void {
        const instance = self.activity.instance orelse return;
        if (self.load.delaying_load_event) {
            if (self.delay_document == null) if (common.documentOf(instance)) |doc| {
                self.delay_document = same_object.Link.to(doc);
            };
        } else if (self.delay_document) |link| {
            self.delay_document = null;
            if (link.isLive()) dom.document_lifecycle.loadDelayMayHaveEnded(link.instance);
        }
    }
    fn register(self: *InternalState) !void {
        const instance = self.activity.instance orelse return error.InvalidStateError;
        if (common.liveRegistry(instance.ctx)) |registry| try registry.add(instance, instance.ctx);
    }
    fn unregister(self: *InternalState) void {
        const instance = self.activity.instance orelse return;
        if (common.liveRegistry(instance.ctx)) |registry| registry.remove(instance);
    }
    fn finish(self: *InternalState, generation: u64) void {
        if (generation != self.load.generation) return;
        self.stopFetch();
        self.load.endLoadDelay(generation);
        // A playing element stays in the live registry, so the document's
        // unload and discard reach it (syncClock).
        if (!self.activity.playing) self.unregister();
        self.syncDelay();
        self.activity.sync();
    }
    /// LoadState.pseudo_classes_changed: a match of :playing, :paused,
    /// :seeking, :buffering or :stalled moved (LoadState.set, the one writer
    /// of what they read), so styles are stale - the way Blink's setters call
    /// Element::PseudoStateChanged.
    fn pseudoClassesChanged(load: *LoadState) void {
        const self: *InternalState = @alignCast(@fieldParentPtr("load", load));
        if (self.activity.instance) |instance| dom.style.dynamicStateChanged(instance);
    }
    fn cancel(self: *InternalState) void {
        self.stopClock();
        self.activity.discardTasks(false);
        self.tracks.takeChange();
        self.load.cancel();
        self.endFetch();
        self.unregister();
        self.syncDelay();
        for (self.pending_play.items) |*promise| engine.releasePromiseCapability(promise);
        self.pending_play.clearRetainingCapacity();
        self.activity.sync();
    }
    fn selectLater(self: *InternalState) !void {
        const generation = self.load.beginSelection();
        self.syncDelay();
        try self.register();
        self.delayUntilSelection();
        try self.awaitSelection(generation);
    }
    fn resumeSelection(self: *InternalState) !void {
        // Children steps 22–25 resume ONE waiting algorithm. Multiple child
        // insertions before its stable section cannot advance its pointer twice.
        // Step 24 can delay document load again, so restore the live registry.
        try self.register();
        self.delayUntilSelection();
        try self.awaitSelection(self.load.generation);
    }
    /// With selection's wait a task (awaitSelection), the document's load
    /// event could fire between the invocation and the synchronous section
    /// that sets the delaying-the-load-event flag (step 4; children step 24).
    /// Chromium sets the flag when the algorithm is invoked
    /// (InvokeResourceSelectionAlgorithm: "3 - Set the media element's
    /// delaying-the-load-event flag to true"), the step's place before HTML
    /// moved it for lazy loading; Crane loads media eagerly, so it does the
    /// same. resource-selection-invoke-set-src.html, -insert-source.html,
    /// -audio-constructor.html and others wait for loadstart before
    /// window.onload; Chrome and Safari pass them. Without an event loop the
    /// microtask runs before any load event can, and nothing changes.
    fn delayUntilSelection(self: *InternalState) void {
        if (!self.hasEventLoop()) return;
        // Step 4 delays the load event only for the Eager state (or with
        // scripting disabled): a lazy element never delays it, a source
        // insertion included (whatwg/html#12972).
        if (self.activity.instance) |instance| if (dom.lazy_load_observer.willLazyLoad(instance)) return;
        self.load.delaying_load_event = true;
        self.syncDelay();
    }
    /// The resource selection algorithm's "await a stable state" (4.8.11.5:
    /// step 4, and children steps 11 and 25), for load(), the insertion
    /// steps, a src attribute set, and a source inserted or failed while
    /// waiting.
    /// Deviation: HTML defines awaiting a stable state as queueing a microtask
    /// (8.1.7.3), which the parser's checkpoint before an inline script runs -
    /// so a parsed <source> fails before that script can give it a src. The
    /// browsers all wait for the current task to end instead: Chromium's
    /// HTMLMediaElement::InvokeResourceSelectionAlgorithm and
    /// ScheduleNextSourceChild start a 0-delay load_timer_ (a TODO there,
    /// crbug.com/593289, would move it to a microtask), Gecko's
    /// QueueSelectResourceTask uses RunInStableState (after the current
    /// task), and WebKit queues a task. media-src-7_1_2.sub.html depends on it:
    /// Chrome, Firefox and Safari pass it 3/3 (wpt.fyi aligned stable runs,
    /// 2026-10-09). So the synchronous section runs in a media element task,
    /// on the element's task source, like its other tasks. A host with no
    /// event loop keeps the stable-state microtask.
    fn hasEventLoop(self: *InternalState) bool {
        const instance = self.activity.instance orelse return false;
        return instance.ctx.getOptionalEventLoop() != null;
    }
    fn awaitSelection(self: *InternalState, generation: u64) !void {
        const instance = self.activity.instance orelse return error.InvalidStateError;
        if (instance.ctx.getOptionalEventLoop() == null) {
            if (self.activity.hasStableFor(generation, stable)) return;
            return self.activity.stable(generation, stable);
        }
        // One pending selection task per load generation.
        var task = self.activity.head;
        while (task) |pending| : (task = pending.next) {
            if (pending.kind == @backingInt(Kind.select) and pending.generation == generation and !pending.cancelled) return;
        }
        try self.queue(.select, null, null);
    }
    fn fail(self: *InternalState) void {
        if (self.load.ready != .nothing) {
            self.fatal(.fatal_network);
            return;
        }
        self.endFetch();
        // A candidate whose resource was fetched (not one its checks rejected
        // before any fetch).
        const fetched = self.load.mode == .children and self.load.phase == .fetching;
        switch (self.load.failCandidate(self.load.generation)) {
            .fetch => invariant.fail(@src(), "failing a candidate never asks for another fetch"),
            .ignored => {},
            .source_error => {
                const target = if (self.candidate) |link| (if (link.isLive()) link.instance else null) else null;
                // Children steps 10–11: error belongs to the source, then await
                // stable state before advancing the live child-list pointer.
                _ = self.queue(.next_source, target, if (target != null) "error" else null) catch {
                    self.cancel();
                    return;
                };
                // Deviation, stated (golden rule 2, the Chrome + Safari majority;
                // user ruling 2026-11-28 4:11 AM ET, lane blk8): when a FETCHED
                // candidate fails and no <source> after the pointer could be a
                // candidate (havePotentialSourceChild), go straight to children
                // step 18's waiting, now - the sources skipped get no error
                // event. HTML's search loop takes each of them as a candidate in
                // turn and fires error at it (children steps 2-11), as Firefox
                // 160 does. Blink HTMLMediaElement::MediaLoadingFailed ->
                // HavePotentialSourceChild -> WaitForSourceChange
                // (third_party/blink/renderer/core/html/media/
                // html_media_element.cc, 157.0.8103.78) and WebKit
                // HTMLMediaElement::mediaLoadingFailed -> havePotentialSourceChild
                // -> waitForSourceChange (Source/WebCore/html/HTMLMediaElement.cpp,
                // 0dea5ba29e) - one code path from before the fork; no newer spec
                // is involved. Chrome 157 and Safari 27.2 fail the seven
                // resource-selection-pointer-*.html files at "error events on c"
                // (wpt.fyi 2358bd4835; Safari insert-br at "a").
                if (fetched and !havePotentialSourceChild(self)) {
                    _ = self.load.nextCandidate(self.load.generation, false, true);
                    self.syncDelay();
                    // Children step 20: queue the end of the load delay, behind
                    // the failed source's error.
                    _ = self.queue(.release_delay, null, null) catch {
                        self.cancel();
                        return;
                    };
                    self.activity.sync();
                    return;
                }
                // Step 11 awaits a stable state. With no <source> left after
                // the pointer, the search loop reaches step 18 (waiting) in
                // that stable state - a microtask, before the error task runs
                // - so the source's error handler reads NETWORK_NO_SOURCE:
                // Chrome 157, Firefox 159 and Safari 27 all do (lane flk4's
                // probe, tmp/probes/flk4-media, 2026-11-23; Chromium's
                // HTMLMediaElement::WaitForSourceChange runs as the source
                // fails). With another <source> after it, the selection is a
                // task (awaitSelection), queued now right behind the error
                // task, as the algorithm reaches step 11: in the failed
                // source's handler networkState is still NETWORK_LOADING in
                // all three, and currentSrc is still the FAILED source in
                // Chrome and Safari (Chromium's load_timer_, started as the
                // source fails, takes the next candidate after the error
                // event) - Firefox, with the spec's microtask, already
                // reports the next source there; Crane follows the two
                // (golden rule 2). Without an event loop, the error task
                // awaits the microtask.
                if (self.hasEventLoop()) {
                    const queued = if (sourceAfterPointer(self) == null)
                        self.activity.stable(self.load.generation, stable)
                    else
                        self.awaitSelection(self.load.generation);
                    queued catch {
                        self.cancel();
                        return;
                    };
                }
            },
            .dedicated_failure => {
                // Chrome, Firefox and Safari set `error` synchronously when
                // entering the dedicated media source failure steps before the
                // queued `error` event task runs (whatwg/html#11155;
                // error-sequence.html subtests 1–2 pass 3/3 on wpt.fyi).
                if (self.activity.instance) |instance| {
                    const error_object = hooks.createError(instance.ctx, .source_not_supported) catch {
                        self.cancel();
                        return;
                    };
                    // Kept only once the edge is drawn (lane traceerr1).
                    self.error_edge.hold(instance, error_object) catch {
                        runtime.gc.releaseOwned(error_object);
                        self.cancel();
                        return;
                    };
                    self.load.error_code = .source_not_supported;
                    self.error_object = error_object;
                }
                self.activity.queuePlay(@backingInt(Kind.failure), self.load.generation, "error", &self.pending_play, "NotSupportedError") catch {
                    self.cancel();
                    return;
                };
            },
        }
        self.activity.sync();
    }
    fn fatal(self: *InternalState, kind: Kind) void {
        self.endFetch();
        self.queue(kind, null, "error") catch self.cancel();
        self.activity.sync();
    }
    fn armProgress(self: *InternalState) !void {
        const instance = self.activity.instance orelse return;
        const timer = instance.ctx.getOptionalTimer() orelse return;
        try self.progress_timer.start(self.load.allocator, timer, 350, progressDue, self);
    }
    fn armStall(self: *InternalState) !void {
        const instance = self.activity.instance orelse return;
        const timer = instance.ctx.getOptionalTimer() orelse return;
        try self.stall_timer.start(self.load.allocator, timer, 3000, stallDue, self);
    }
    fn progressDue(context: *anyopaque) void {
        const self: *InternalState = @ptrCast(@alignCast(context));
        if (!self.activity.fetching or self.activity.instance == null) return;
        if (self.progress.bytes_pending) self.queue(.progress_tick, null, "progress") catch self.cancel();
        if (self.activity.fetching) self.armProgress() catch self.cancel();
    }
    fn stallDue(context: *anyopaque) void {
        const self: *InternalState = @ptrCast(@alignCast(context));
        if (self.activity.fetching and self.activity.instance != null) self.queue(.stalled, null, "stalled") catch self.cancel();
    }
    fn candidateResult(self: *InternalState, result: LoadState.CandidateResult) !void {
        switch (result) {
            .ignored => {},
            .fetch => try self.fetchCurrent(),
            .source_error, .dedicated_failure => {
                // candidate() already chose the failure branch; let fail() own
                // its task creation without changing which mode was selected.
                self.load.phase = .selecting;
                self.fail();
            },
        }
    }
    fn fetchCurrent(self: *InternalState) !void {
        const instance = self.activity.instance orelse return;
        // The resource fetch algorithm's fetch needs a browsing context:
        // with none the candidate fails, unfetched (common.hasBrowsingContext).
        if (!common.hasBrowsingContext(instance)) {
            self.fail();
            return;
        }
        // Step 6, "If mode is remote", substep 1: the optional deferral.
        if (try defersFetch(self, instance) and self.load.deferFetch(self.load.generation)) {
            self.deferred_released = false;
            self.deferred_asked = false;
            // Substep 1.2: queue suspend.
            try self.event("suspend");
            // Substep 1.3: queue the task that stops delaying the load event.
            _ = try self.queue(.deferred_release, null, null);
            return;
        }
        try self.startFetch(instance);
    }
    /// Step 6, substeps 2 on: the request, and the fetch.
    fn startFetch(self: *InternalState, instance: *runtime.Instance) !void {
        var cors = try get_crossOrigin(instance);
        defer if (cors) |*value| value.deinit(instance.ctx.allocator);
        const setting = html.script_request.corsSettingFromAttribute(if (cors) |value| value.asSlice() else null);
        const destination: @import("fetch").internal.Destination = if (std.mem.eql(u8, instance.vtable.name, "HTMLAudioElement")) .audio else .video;
        const request = try common.requestFor(instance, self.load.currentSrc(), destination, setting);
        self.fetch_document = if (common.documentOf(instance)) |document| same_object.Link.to(document) else null;
        self.activity.fetching = true;
        self.activity.sync();
        self.resource.start(request) catch {
            self.fail();
            return;
        };
        try self.armProgress();
        try self.armStall();
    }
    /// Something asked for the resource of an element whose fetch is
    /// deferred - play(), or its preload attribute leaving the None state:
    /// substep 1.5's "implementation-defined event". The fetch starts now,
    /// or, while substep 1.3's task has not run yet (substep 1.4), when it
    /// runs. Nothing when no fetch is deferred.
    fn askForResource(self: *InternalState) void {
        if (self.load.phase != .fetch_deferred) return;
        if (!self.deferred_released) {
            self.deferred_asked = true;
            return;
        }
        self.resumeDeferredFetch();
    }
    /// Substeps 1.6-1.7, then the fetch (substep 2 on).
    fn resumeDeferredFetch(self: *InternalState) void {
        const instance = self.activity.instance orelse return;
        if (!self.load.resumeFetch(self.load.generation)) return;
        self.register() catch {
            self.cancel();
            return;
        };
        self.syncDelay();
        self.startFetch(instance) catch self.fail();
    }
    fn queueRead(context: *anyopaque) void {
        const self: *InternalState = @ptrCast(@alignCast(context));
        if (self.read_queued or self.activity.instance == null) return;
        self.read_queued = true;
        _ = self.queue(.read, null, null) catch self.cancel();
    }
    fn read(self: *InternalState) !void {
        while (try self.resource.next()) |piece| {
            switch (piece) {
                .headers => |response| {
                    if (response.response_type == .@"error" or response.status < 200 or response.status >= 300) {
                        self.fail();
                        return;
                    }
                    const mime = (try @import("fetch").internal.mime.extractMimeEssence(self.load.allocator, &response.header_list)) orelse try self.load.allocator.dupe(u8, "");
                    defer self.load.allocator.free(mime);
                    self.decoder = try backend.Decoder.open(self.activity.instance.?.ctx, mime);
                },
                .bytes => |bytes| {
                    if (bytes.len != 0) {
                        self.progress.received();
                        try self.armStall();
                    }
                    if (self.decoder) |decoder| if (try self.decoded(decoder.push(bytes, false), false)) return;
                },
                .eof => {
                    if (self.decoder) |decoder| if (try self.decoded(decoder.push("", true), true)) return;
                    if (self.load.ready == .nothing) {
                        self.fail();
                        return;
                    }
                    // "Once the entire media resource has been fetched (but
                    // potentially before any of it has been decoded)": fire
                    // progress, then set networkState to NETWORK_IDLE and fire
                    // suspend (4.8.11.5, the media data processing steps). A
                    // body that arrives before the 350ms progress timer first
                    // fires gets its progress here. networkState is already
                    // NETWORK_IDLE when progress dispatches, as in Chrome and
                    // Safari (networkState_during_progress.html: Chrome 2/4,
                    // Safari 2/4, Firefox 4/4 on wpt.fyi, 2026-10-09).
                    try self.event("progress");
                    self.load.suspendFetch(self.load.generation);
                    self.syncDelay();
                    try self.event("suspend");
                    self.finish(self.load.generation);
                    return;
                },
                .failed => {
                    self.fail();
                    return;
                },
            }
        }
    }
    /// Media data processing for one decoder answer; `end_of_stream` says it
    /// answered the last push. True when the resource failed.
    fn decoded(self: *InternalState, result: backend.Result, end_of_stream: bool) !bool {
        switch (result) {
            .unsupported, .decode_error => {
                // Before metadata the resource is unusable: the candidate
                // fails (the dedicated failure, or the next source). After
                // it, this is the fatal decode error steps (MEDIA_ERR_DECODE),
                // never a network error.
                if (self.load.ready == .nothing) self.fail() else self.fatal(.fatal_decode);
                return true;
            },
            .need_more => {},
            .metadata, .current_data => |metadata| {
                // The duration first, then the ready state (processing steps:
                // durationchange is queued before loadedmetadata).
                if (self.load.setDuration(metadata.duration)) try self.event("durationchange");
                const data_kind: LoadState.Data = if (result == .current_data) .current_data else .metadata;
                const reported: backend.VideoSize = .{ .width = metadata.width, .height = metadata.height };
                const change = self.load.decoderData(self.load.generation, data_kind, end_of_stream, self.looping()) orelse {
                    self.followSize(reported);
                    return false;
                };
                if (change.loadedmetadata) try self.metadataSize(reported) else self.followSize(reported);
                try self.readyChanged(change);
            },
        }
        return false;
    }

    fn isVideo(self: *InternalState) bool {
        const instance = self.activity.instance orelse return false;
        return std.mem.eql(u8, instance.vtable.name, "HTMLVideoElement");
    }

    /// The size of the frame at the current playback position: what the
    /// decoder knows of it, else what its last answer reported.
    fn frameSize(self: *InternalState, reported: ?backend.VideoSize) ?backend.VideoSize {
        if (self.decoder) |decoder| if (decoder.videoSizeAt(self.load.position)) |size| return size;
        const size = reported orelse return null;
        if (size.width == 0 and size.height == 0) return null;
        return size;
    }

    /// Media data processing, "once enough of the media data has been
    /// fetched to determine the duration of the media resource and its
    /// dimensions", step 5 (4.8.11.5): "For video elements, set the
    /// videoWidth and videoHeight attributes, and queue a media element
    /// task given the media element to fire an event named resize at the
    /// media element." Between durationchange and loadedmetadata.
    /// Deviation: only when the resource has video, as Gecko does
    /// (HTMLMediaElement::MetadataLoaded: `if (IsVideo() && HasVideo())
    /// QueueEvent(u"resize")`) and Chromium does (WebMediaPlayerImpl reports
    /// a natural size, so HTMLMediaElement::SizeChanged fires resize, only for
    /// a pipeline with video): an audio resource in a video element fires none.
    fn metadataSize(self: *InternalState, reported: backend.VideoSize) !void {
        if (!self.isVideo()) return;
        const size = self.frameSize(reported) orelse {
            self.video_size = .{ .width = 0, .height = 0 };
            return;
        };
        self.video_size = size;
        try self.event("resize");
    }

    /// HTML 4.8.8: "Whenever the natural width or natural height of the
    /// video changes ..., if the element's readyState attribute is not
    /// HAVE_NOTHING, the user agent must queue a media element task given the
    /// media element to fire an event named resize at the media element."
    /// Fired only on a real change (Gecko HTMLMediaElement::UpdateMediaSize
    /// compares with the size it holds). A position whose size the decoder
    /// does not know keeps the last one.
    fn followSize(self: *InternalState, reported: ?backend.VideoSize) void {
        if (!self.isVideo() or self.load.ready == .nothing) return;
        const size = self.frameSize(reported) orelse return;
        if (size.width == self.video_size.width and size.height == self.video_size.height) return;
        self.video_size = size;
        self.event("resize") catch self.cancel();
    }

    /// Queue what a ready-state change asks (4.8.11.7), in its order.
    fn readyChanged(self: *InternalState, change: LoadState.ReadyChange) !void {
        if (change.loadedmetadata) try self.event("loadedmetadata");
        if (change.loadeddata) {
            self.syncDelay();
            try self.event("loadeddata");
        }
        if (change.timeupdate_waiting) {
            try self.event("timeupdate");
            try self.event("waiting");
        }
        if (change.canplay) try self.event("canplay");
        if (change.notify_playing) try self.notifyPlaying();
        if (change.canplaythrough) {
            try self.event("canplaythrough");
            try self.autoplay();
        }
        self.syncClock();
    }

    /// The autoplay substeps after canplaythrough (4.8.11.7; LoadState.autoplay
    /// numbers them). "Eligible for autoplay": the model checks the can
    /// autoplay flag and paused; here, the autoplay attribute, that the node
    /// document's active sandboxing flag set lacks the sandboxed automatic
    /// features flag (set by a sandbox without allow-scripts), and that the
    /// document is allowed to use the "autoplay" feature. The lazy loading
    /// condition always holds: Crane loads every media element eagerly.
    fn autoplay(self: *InternalState) !void {
        const instance = self.activity.instance orelse return;
        if (!(try interfaces.Element.call_hasAttribute(instance, .initInterned("autoplay")))) return;
        if (automaticFeaturesSandboxed(instance)) return;
        // TODO(permissions-policy): "allowed to use" the "autoplay" feature
        // (default allowlist 'self'). No document carries a permissions policy
        // yet (src/html/permissions_policy.zig is not delivered), so every
        // document is allowed, as a top-level or same-origin one is.
        const steps = self.load.autoplay() orelse return;
        // Step 2: the show poster flag was set; time marches on.
        if (steps.time_marches_on) self.timeMarchesOn(false);
        if (steps.play_event) try self.event("play");
        if (steps.notify_playing) try self.notifyPlaying();
    }

    /// The official playback position, just set, stays until the next stable
    /// state: script reading currentTime in this task sees it.
    fn holdOfficial(self: *InternalState) void {
        self.official_fresh = true;
        if (self.activity.hasStableFor(self.load.generation, clearOfficial)) return;
        self.activity.stable(self.load.generation, clearOfficial) catch {
            self.official_fresh = false;
        };
    }

    /// Notify about playing: take the pending play promises; a task fires
    /// playing, then resolves them.
    fn notifyPlaying(self: *InternalState) !void {
        try self.activity.queueResolve(@backingInt(Kind.playing), self.load.generation, "playing", &self.pending_play);
    }

    fn looping(self: *InternalState) bool {
        const instance = self.activity.instance orelse return false;
        return interfaces.Element.call_hasAttribute(instance, .initInterned("loop")) catch false;
    }

    // ------------------------------------------------------------------
    // Time marches on: the text track cues (4.8.11.8)
    // ------------------------------------------------------------------

    /// A cue of a hidden or showing text track, where text track cue order
    /// puts it: its track's place in the list of text tracks, then its place
    /// in its track's list of cues (kept in text track cue order).
    const TrackedCue = struct {
        cue: *runtime.Instance,
        track: *runtime.Instance,
        /// The track's list of cues, which owns the cue.
        list: *runtime.Instance,
        track_index: usize,
        cue_index: usize,
        start: f64,
        end: f64,

        fn order(a: TrackedCue, b: TrackedCue) std.math.Order {
            if (a.track_index != b.track_index) return std.math.order(a.track_index, b.track_index);
            return std.math.order(a.cue_index, b.cue_index);
        }
    };

    /// One of time marches on's prepared events (step 9).
    const CueEvent = struct {
        time: f64,
        cue: TrackedCue,
        exit: bool,

        fn lessThan(_: void, a: CueEvent, b: CueEvent) bool {
            // Step 13: earlier times first; then text track cue order; then
            // enter before exit.
            if (a.time != b.time) return a.time < b.time;
            switch (a.cue.order(b.cue)) {
                .lt => return true,
                .gt => return false,
                .eq => return !a.exit and b.exit,
            }
        }
    };

    fn inCues(cues: []const TrackedCue, cue: *runtime.Instance) bool {
        for (cues) |each| if (each.cue == cue) return true;
        return false;
    }

    /// The time marches on steps (HTML 4.8.11.8). `normal` says the current
    /// playback position got here through its usual monotonic increase
    /// during normal playback (the clock's tick), not a seek or another
    /// change. Step 6's timeupdate is the clock's own (`clockDue`, every
    /// 250 ms of normal playback, as Chromium and Gecko pace it), and step
    /// 18's rules for updating the text track rendering have no renderer to
    /// update: Crane draws nothing.
    fn timeMarchesOn(self: *InternalState, normal: bool) void {
        self.cuesMarch(normal) catch self.cancel();
    }

    fn cuesMarch(self: *InternalState, normal: bool) !void {
        const instance = self.activity.instance orelse return;
        const allocator = self.load.allocator;
        const position = self.load.position;
        // Step 3, read before this run sets it.
        const last_time = self.cues_last_time;
        self.cues_last_time = position;
        var current: std.ArrayListUnmanaged(TrackedCue) = .empty;
        defer current.deinit(allocator);
        var other: std.ArrayListUnmanaged(TrackedCue) = .empty;
        defer other.deinit(allocator);
        // Steps 1-2: the cues of the hidden and showing tracks - current
        // when they start at or before the current playback position and end
        // after it, other otherwise. While readyState is HAVE_NOTHING no cue
        // is current: the active flag is unset whenever readyState goes back
        // to HAVE_NOTHING (4.8.11.11.1), and Chrome and Safari collect no
        // current cue until there is media data (Blink's
        // CueTimeline::TimeMarchesOn and WebKit's
        // HTMLMediaElement::updateActiveTextTrackCues test
        // readyState != HAVE_NOTHING before collecting the overlapping cues;
        // read at chromium and WebKit main, 2026-11-23). No newer spec is
        // involved: golden rule 2, the two-browser majority
        // (track-element/track-active-cues.html: no cue is active when the
        // media fails to load).
        const no_data = self.load.ready == .nothing;
        if (self.text_tracks) |list| {
            const tracks = try interfaces.TextTrackList.get_length(list);
            for (0..tracks) |track_index| {
                const track = try interfaces.TextTrackList.call_getter(list, @intCast(track_index));
                if ((try interfaces.TextTrack.get_mode(track)) == ._disabled_) continue;
                // Read natively: reading a cue here hands none to script
                // (an event at one does, below).
                const cues = hooks.trackCueList(track) orelse continue;
                for (hooks.cueListItems(cues), 0..) |entry, cue_index| {
                    const cue = entry.link.instance;
                    const tracked: TrackedCue = .{
                        .cue = cue,
                        .track = track,
                        .list = cues,
                        .track_index = track_index,
                        .cue_index = cue_index,
                        .start = try interfaces.TextTrackCue.get_startTime(cue),
                        .end = try interfaces.TextTrackCue.get_endTime(cue),
                    };
                    if (!no_data and tracked.start <= position and tracked.end > position) {
                        try current.append(allocator, tracked);
                    } else try other.append(allocator, tracked);
                }
            }
        }
        // Step 4: missed cues - only after the usual monotonic increase:
        // the other cues that started at or after the last time and ended by
        // now.
        var missed: std.ArrayListUnmanaged(TrackedCue) = .empty;
        defer missed.deinit(allocator);
        if (normal) if (last_time) |last| for (other.items) |tracked| {
            if (tracked.start >= last and tracked.end <= position) try missed.append(allocator, tracked);
        };
        // Step 5: no missed cue that was newly introduced; then empty that
        // list.
        var index: usize = 0;
        while (index < missed.items.len) {
            var introduced = false;
            for (self.newly_introduced.items) |link| if (link.isLive() and link.instance == missed.items[index].cue) {
                introduced = true;
            };
            if (introduced) _ = missed.orderedRemove(index) else index += 1;
        }
        self.newly_introduced.clearRetainingCapacity();
        // Step 7: nothing changed - every current cue active, no other cue
        // active, nothing missed.
        var changed = missed.items.len != 0;
        for (current.items) |tracked| {
            if (!hooks.cueActive(tracked.cue)) changed = true;
        }
        for (other.items) |tracked| {
            if (hooks.cueActive(tracked.cue)) changed = true;
        }
        if (!changed) return;
        // Step 8: during normal playback, an other cue with its pause-on-exit
        // flag set that was active or is missed pauses the element at once.
        if (normal) for (other.items) |tracked| {
            if (!(try interfaces.TextTrackCue.get_pauseOnExit(tracked.cue))) continue;
            if (hooks.cueActive(tracked.cue) or inCues(missed.items, tracked.cue)) {
                try interfaces.HTMLMediaElement.call_pause(instance);
                break;
            }
        };
        // Steps 9-12: the events. Missed cues enter at their start time;
        // other cues that were active, or missed, exit at the later of their
        // end and start times; current cues not yet active enter at their
        // start time.
        var events: std.ArrayListUnmanaged(CueEvent) = .empty;
        defer events.deinit(allocator);
        for (missed.items) |tracked| try events.append(allocator, .{ .time = tracked.start, .cue = tracked, .exit = false });
        for (other.items) |tracked| {
            if (hooks.cueActive(tracked.cue) or inCues(missed.items, tracked.cue)) try events.append(allocator, .{ .time = @max(tracked.end, tracked.start), .cue = tracked, .exit = true });
        }
        for (current.items) |tracked| {
            if (!hooks.cueActive(tracked.cue)) try events.append(allocator, .{ .time = tracked.start, .cue = tracked, .exit = false });
        }
        // Step 13.
        std.mem.sort(CueEvent, events.items, {}, CueEvent.lessThan);
        // Step 14: a media element task per event, in order. An event at a
        // cue hands it to script: its list keeps it by an edge from now on.
        for (events.items) |prepared| {
            hooks.cueListExpose(prepared.cue.list, prepared.cue.cue);
            try self.queue(.event, prepared.cue.cue, if (prepared.exit) "exit" else "enter");
        }
        // Steps 15-16: each affected track once, in list order: cuechange at
        // the TextTrack, then at its track element if it has one.
        var affected: std.ArrayListUnmanaged(TrackedCue) = .empty;
        defer affected.deinit(allocator);
        for (events.items) |prepared| {
            var seen = false;
            for (affected.items) |each| if (each.track_index == prepared.cue.track_index) {
                seen = true;
            };
            if (!seen) try affected.append(allocator, prepared.cue);
        }
        std.mem.sort(TrackedCue, affected.items, {}, struct {
            fn lessThan(_: void, a: TrackedCue, b: TrackedCue) bool {
                return a.track_index < b.track_index;
            }
        }.lessThan);
        for (affected.items) |tracked| {
            try self.queue(.event, tracked.track, "cuechange");
            if (trackElementOf(instance, tracked.track)) |element| try self.queue(.event, element, "cuechange");
        }
        // Step 17.
        for (current.items) |tracked| hooks.setCueActive(tracked.cue, true);
        for (other.items) |tracked| hooks.setCueActive(tracked.cue, false);
    }

    /// Unset the active flag of every cue of every text track - "whenever
    /// the media element's readyState is changed back to HAVE_NOTHING"
    /// (4.8.11.11.1).
    fn deactivateCues(self: *InternalState) void {
        const list = self.text_tracks orelse return;
        const tracks = interfaces.TextTrackList.get_length(list) catch return;
        for (0..tracks) |track_index| {
            const track = interfaces.TextTrackList.call_getter(list, @intCast(track_index)) catch return;
            const cues = hooks.trackCueList(track) orelse continue;
            for (hooks.cueListItems(cues)) |entry| hooks.setCueActive(entry.link.instance, false);
        }
    }

    // ------------------------------------------------------------------
    // The media timeline's clock (4.8.11.8)
    // ------------------------------------------------------------------

    /// Move the current playback position to now, if potentially playing.
    fn advanceClock(self: *InternalState) void {
        const anchor = self.clock_anchor orelse return;
        const now = clock.monotonicNanos();
        self.clock_anchor = now;
        const elapsed = @as(f64, @floatFromInt(now - anchor)) / std.time.ns_per_s;
        switch (self.load.advance(elapsed, self.looping())) {
            .none => {},
            .end => self.reachedEnd(),
            // Playing backwards to the start: a timeupdate task only.
            .start => {
                self.load.official_position = self.load.position;
                self.event("timeupdate") catch self.cancel();
                self.syncClock();
            },
        }
    }

    /// Start or stop the clock to match "potentially playing".
    fn syncClock(self: *InternalState) void {
        const playing = self.load.potentiallyPlaying(self.looping());
        if (playing) {
            if (self.clock_anchor == null) self.clock_anchor = clock.monotonicNanos();
            if (!self.clock_timer.pending()) self.armClock() catch self.cancel();
        } else {
            self.clock_anchor = null;
            self.clock_timer.cancel();
        }
        if (self.activity.playing != playing) {
            self.activity.playing = playing;
            // While it plays, the element is in its agent's live registry,
            // as while it fetches: unloading and discarding its document
            // cancel it (cancelRealm), stopping the clock and its timer.
            if (playing) {
                self.register() catch self.cancel();
            } else if (!self.activity.fetching) self.unregister();
            self.activity.sync();
        }
    }

    fn stopClock(self: *InternalState) void {
        self.clock_anchor = null;
        self.clock_timer.cancel();
        if (self.activity.playing) {
            self.activity.playing = false;
            self.activity.sync();
        }
    }

    /// The next "time marches on": 250ms from now, or sooner if the end of
    /// the media resource comes first.
    fn armClock(self: *InternalState) !void {
        const instance = self.activity.instance orelse return;
        const timer = instance.ctx.getOptionalTimer() orelse return;
        var delay = timeupdate_interval_ms;
        const rate = self.load.playback_rate;
        if (rate > 0 and !std.math.isNan(self.load.duration)) {
            const remaining_ms = (self.load.duration - self.load.position) / rate * std.time.ms_per_s;
            if (remaining_ms < @as(f64, @floatFromInt(delay))) delay = @intFromFloat(@max(0, @ceil(remaining_ms)));
        }
        try self.clock_timer.start(self.load.allocator, timer, delay, clockDue, self);
    }

    fn clockDue(context: *anyopaque) void {
        const self: *InternalState = @ptrCast(@alignCast(context));
        if (self.activity.instance == null) return;
        self.advanceClock();
        // The position moved through its usual monotonic increase: time
        // marches on for the cues (its timeupdate follows below).
        self.timeMarchesOn(true);
        if (self.activity.instance == null) return;
        // The frame at the new position may have another size.
        self.followSize(null);
        if (!self.load.potentiallyPlaying(self.looping())) return;
        // Time marches on, during normal playback: timeupdate.
        self.load.official_position = self.load.position;
        self.event("timeupdate") catch {
            self.cancel();
            return;
        };
        self.armClock() catch self.cancel();
    }

    /// "When the current playback position reaches the end of the media
    /// resource when the direction of playback is forwards" (4.8.11.8).
    fn reachedEnd(self: *InternalState) void {
        self.load.official_position = self.load.position;
        // Step 1: a loop attribute seeks to the earliest possible position.
        // reachedEnd() runs inside advanceClock() while position is still at
        // duration; perform the seek directly without re-entering advanceClock().
        if (self.looping()) {
            self.performSeek(0) catch self.cancel();
            return;
        }
        // No more data in the direction of playback: HAVE_CURRENT_DATA, which
        // queues nothing since playback has ended.
        _ = self.load.changeReady(self.load.readyNow(false), false);
        self.syncClock();
        // Step 3: the task that fires timeupdate, pauses, and fires ended.
        self.queue(.reached_end, null, null) catch self.cancel();
    }

    // ------------------------------------------------------------------
    // Seeking (4.8.11.9)
    // ------------------------------------------------------------------

    /// The seek algorithm, to `target`. Every byte of the resource is held,
    /// so the data for any position is available at once (step 12).
    fn seek(self: *InternalState, target: f64) !void {
        // Account for elapsed playback time up to the seek call before moving.
        self.advanceClock();
        try self.performSeek(target);
    }

    /// Seek steps 2-13 without re-advancing the clock (called by `seek` after
    /// advancing the clock and by `reachedEnd` from inside `advanceClock`).
    fn performSeek(self: *InternalState, target: f64) !void {
        // Steps 2-11: nothing with no resource; the position moves now.
        _ = self.load.beginSeek(target) orelse return;
        self.holdOfficial();
        try self.seekInParallel();
    }

    /// Seek steps 10-13, once the position is set.
    fn seekInParallel(self: *InternalState) !void {
        try self.event("seeking");
        // The data at the new position decides the ready state (HAVE_ENOUGH_DATA
        // again after the end, for a resource fully held).
        try self.readyChanged(self.load.changeReady(self.load.readyNow(self.looping()), self.looping()));
        // Step 13: await a stable state.
        try self.activity.stable(self.load.generation, seekStable);
    }

    fn internalPause(self: *InternalState) !void {
        // The current playback position up to now, before it stops moving.
        self.advanceClock();
        if (!self.load.pause()) return;
        self.syncClock();
        // Internal pause steps 2.2-2.3: take the pending play promises; one task
        // fires timeupdate and pause, then rejects them.
        try self.activity.queuePlay(@backingInt(Kind.pause), self.load.generation, "pause", &self.pending_play, "AbortError");
    }
};

fn seekStable(context: *anyopaque, generation: u64) void {
    const self: *InternalState = @ptrCast(@alignCast(context));
    if (generation != self.load.generation) return;
    // Step 14: only the newest seek finishes.
    if (!self.load.finishSeek(self.load.seek_id)) return;
    // The frame at the new position may have another size.
    self.followSize(null);
    // Step 16: time marches on.
    self.timeMarchesOn(false);
    if (self.activity.instance == null) return;
    // Steps 17-18: timeupdate, then seeked.
    self.event("timeupdate") catch {
        self.cancel();
        return;
    };
    self.event("seeked") catch self.cancel();
    self.syncClock();
}

fn clearOfficial(context: *anyopaque, _: u64) void {
    const self: *InternalState = @ptrCast(@alignCast(context));
    self.official_fresh = false;
}

fn data(instance: *runtime.Instance) *InternalState {
    return instance.getState(State).own._internal.?;
}
fn abortOwner(context: *anyopaque) void {
    const self: *InternalState = @ptrCast(@alignCast(context));
    self.cancel();
}
fn freeOwner(context: *anyopaque) void {
    const self: *InternalState = @ptrCast(@alignCast(context));
    self.resource.stop();
    self.load.deinit();
    if (self.src_url) |url| self.load.allocator.free(url);
    self.pending_play.deinit(self.load.allocator);
    self.newly_introduced.deinit(self.load.allocator);
    self.activity.microtasks.deinit(self.load.allocator);
    self.arena.destroy(InternalState, self);
}
/// The states of the elements no deinit has reached yet, by element: the
/// orphans' are what is left at the Browser's end. The blocks are not the
/// registry's (`set`): `freeOwner` returns each.
const Registry = runtime.InstanceRegistry(.html_media_element, InternalState);

/// `dom.teardown_sweeps`: free the state of every media element of `scope`'s
/// Browser that no deinit reached - an orphan, removed from its tree while
/// script held no wrapper of it - at the Browser's end. Its removal canceled
/// it (`removed`: no fetch, no clock, no decoder, its play promises
/// released), and the realm's end and the event loop's, before this, dropped
/// its stable sections and tasks; so it is idle, and goes as its last task
/// would have let it go (`freeOwner`). One still holding work is left to
/// that work rather than freed under it.
fn sweepRemaining(scope: *runtime.BrowserScope) void {
    var entries = Registry.iterator(scope) orelse return;
    while (entries.next()) |entry| {
        const self = entry.internal;
        // The element is not deinit'd and never will be: stop any active clock,
        // fetch or decoder (removed() pauses rather than cancels, HTML 4.8.11.8)
        // and release nothing to script (an orphan has no wrapper to keep).
        self.stopClock();
        self.endFetch();
        self.activity.discardTasks(false);
        self.activity.instance = null;
        self.activity.kept_alive = false;
        for (self.pending_play.items) |*promise| engine.releasePromiseCapability(promise);
        self.pending_play.clearRetainingCapacity();
        self.activity.maybeFree();
    }
    Registry.clear(scope);
}
pub fn init(allocator: std.mem.Allocator, comptime StateType: type, vtable: *const runtime.VTable, ctx: runtime.Context) !*runtime.Instance {
    const instance = try interfaces.HTMLElement.initWithState(allocator, StateType, vtable, ctx);
    instance.getState(State).own._internal = null;
    errdefer instance.releaseIfUnwrapped(runtime.SlabAllocator.generationOf(instance));
    const arena = runtime.arenaOf(instance);
    const self = try arena.create(InternalState);
    errdefer arena.destroy(InternalState, self);
    self.* = .{ .arena = arena, .activity = .{ .allocator = allocator, .instance = instance, .owner = self, .run = runTask, .abort = abortOwner, .free = freeOwner, .source_of = taskSource }, .resource = .{ .allocator = allocator, .ctx = ctx, .owner = self, .notify = InternalState.queueRead }, .load = LoadState.init(allocator) };
    self.load.pseudo_classes_changed = InternalState.pseudoClassesChanged;
    try Registry.set(instance, self);
    instance.getState(State).own._internal = self;
    return instance;
}
pub fn deinit(instance: *runtime.Instance) void {
    const state = instance.getState(State);
    if (state.own._internal) |self| {
        state.own._internal = null;
        // Its own exit from here: the sweep is for the states no deinit
        // reaches.
        Registry.remove(instance);
        self.cancel();
        self.object_edge.release(instance);
        self.error_edge.release(instance);
        if (self.text_tracks) |list| self.tracks_keep.release(list, severList);
        self.activity.detach();
        self.activity.maybeFree();
    }
    interfaces.HTMLElement.deinit(instance);
}
pub fn installHooks() void {
    dom.attribute_change_steps.install("audio", attributeChanged);
    dom.attribute_change_steps.install("video", attributeChanged);
    dom.media_elements.installMediaElement(delaysLoad, trackParentChanged, trackModeChanged, cuesChanged, naturalSize, selectorState);
    dom.mutation.registerInsertionStepsCallback(inserted) catch @panic("media insertion hook allocation");
    dom.mutation.registerRemovingStepsCallback(removed) catch @panic("media removing hook allocation");
    dom.mutation.registerMovingStepsCallback(moved) catch @panic("media moving hook allocation");
    dom.document_fetches.install(.{ .discard = cancelRealm, .prepare_abort = prepareDocumentAbort, .abort = abortDocument });
    dom.unloading_cleanup.install(cancelRealm);
    // The states no deinit reached - orphaned media elements' - at their
    // Browser's end.
    dom.teardown_sweeps.install(.element_types, &sweepRemaining);
}
/// HTML 4.16.3: selectors read the actual owner's state, without events.
fn selectorState(instance: *runtime.Instance) ?dom.media_elements.SelectorState {
    if (instance.stateAs(State) == null) return null;
    const self = data(instance);
    const matches = self.load.pseudoClasses();
    return .{
        .paused = matches.paused,
        .seeking = matches.seeking,
        .buffering = matches.buffering,
        .stalled = matches.stalled,
        .muted = get_muted(instance) catch false,
        // HTML 4.8.11.13: this UA does not lock playback volume.
        .volume_locked = false,
    };
}

fn cancelRealm(ctx: runtime.Context) void {
    const registry = common.liveRegistry(ctx) orelse return;
    var index = registry.entries.len;
    while (index > 0) {
        index -= 1;
        if (index >= registry.entries.len) continue;
        const entry = registry.entries.get(index).?;
        if (entry.realm != @as(*anyopaque, @ptrCast(ctx))) continue;
        const instance: *runtime.Instance = @ptrCast(@alignCast(entry.instance));
        if (common.isMedia(instance)) data(instance).cancel();
    }
}
fn prepareDocumentAbort(document: *runtime.Instance) bool {
    const registry = common.liveRegistry(document.ctx) orelse return false;
    var canceled = false;
    for (registry.entries.toSlice()) |entry| {
        const instance: *runtime.Instance = @ptrCast(@alignCast(entry.instance));
        if (!common.isMedia(instance)) continue;
        const self = data(instance);
        const link = self.fetch_document orelse continue;
        if (!self.activity.fetching or link.instance != document or !link.isLive()) continue;
        self.document_abort_pending = self.load.generation;
        canceled = true;
    }
    return canceled;
}
fn abortDocument(document: *runtime.Instance) void {
    const registry = common.liveRegistry(document.ctx) orelse return;
    while (true) {
        const self: *InternalState = blk: {
            for (registry.entries.toSlice()) |entry| {
                const instance: *runtime.Instance = @ptrCast(@alignCast(entry.instance));
                if (!common.isMedia(instance)) continue;
                const candidate = data(instance);
                const link = candidate.fetch_document orelse continue;
                if (candidate.document_abort_pending != null and link.instance == document and link.isLive()) break :blk candidate;
            }
            return;
        };
        const generation = self.document_abort_pending.?;
        self.document_abort_pending = null;
        if (generation != self.load.generation or !self.activity.fetching) continue;
        const instance = self.activity.instance orelse continue;
        engine.runInRealm(instance.ctx, documentAbortSteps, self) catch self.cancel();
    }
}
fn documentAbortSteps(context: ?*anyopaque) void {
    const self: *InternalState = @ptrCast(@alignCast(context.?));
    const instance = self.activity.instance orelse return;
    // User-aborted media fetching, steps 1–6. Only resource tasks are
    // invalidated; text-track list notifications are independent of this load.
    var task = self.activity.head;
    while (task) |pending| : (task = pending.next) {
        if (pending.resource_bound) pending.cancelled = true;
    }
    self.endFetch();
    self.load.cancel();
    self.load.error_code = .aborted;
    self.load.phase = .failed;
    const object = hooks.createError(instance.ctx, .aborted) catch {
        self.cancel();
        return;
    };
    // Kept only once the edge is drawn (lane traceerr1).
    self.error_edge.hold(instance, object) catch {
        runtime.gc.releaseOwned(object);
        self.cancel();
        return;
    };
    self.error_object = object;
    self.event("abort") catch {
        self.cancel();
        return;
    };
    if (self.load.ready == .nothing) {
        self.load.set(.network, .empty);
        self.load.show_poster = true;
        self.event("emptied") catch {
            self.cancel();
            return;
        };
    } else self.load.set(.network, .idle);
    self.unregister();
    self.syncDelay();
    self.activity.sync();
}
/// The video's natural size, for HTMLVideoElement's videoWidth and
/// videoHeight (dom.media_elements.videoSize).
fn naturalSize(instance: *runtime.Instance) dom.media_elements.VideoSize {
    const self = instance.getState(State).own._internal orelse return .{};
    return .{ .width = self.video_size.width, .height = self.video_size.height };
}
/// Whether the element's node document's active sandboxing flag set has the
/// sandboxed automatic features browsing context flag (HTML 7.1.5): it was
/// sandboxed without allow-scripts, by its iframe's sandbox attribute, its
/// container's sandbox, or its response's CSP sandbox directive
/// (content-security-policy/sandbox/autoplay-disabled-by-csp.html; Chrome,
/// Firefox and Safari block that autoplay).
fn automaticFeaturesSandboxed(instance: *runtime.Instance) bool {
    const document = common.documentOf(instance) orelse return false;
    return dom.document_scripts.activeSandboxingFlags(document).automatic_features;
}
/// Whether the resource fetch algorithm takes step 6's optional substep 1
/// for this fetch ("If mode is remote"; the expected behaviour "if the user
/// agent intends to not attempt to fetch the resource until the user requests
/// it explicitly (e.g. as a way to implement the preload attribute's none
/// keyword)"): the preload attribute is in the None state and nothing has
/// asked for the resource. All three browsers take it, and agree on what
/// asks (golden rule 2; read at chromium 14223f9c, firefox 0fc5992a, WebKit
/// 3dc2cc4d):
/// - Blink: HTMLMediaElement::LoadResource -> DeferLoad when
///   EffectivePreloadType() is kPreloadNone; an autoplay element is
///   kPreloadAuto there; load() and play() set ignore_preload_none_
///   (SetIgnorePreloadNone), a new src clears it; SetPlayerPreload ->
///   StartDeferredLoad when preload leaves none.
/// - Gecko: HTMLMediaElement::UpdatePreloadAction -> SuspendLoad for
///   PRELOAD_NONE; autoplay or a playing element is PRELOAD_ENOUGH, an
///   explicit load() forces PRELOAD_METADATA (mIsDoingExplicitLoad), and a
///   preload change resumes (ResumeLoad).
/// - WebKit: m_preload None postpones prepareToPlay, which load() queues and
///   playback calls.
/// So an explicit load() fetches in all three (Gecko metadata only - Crane
/// has no partial preload: it fetches the resource whole). A MediaSource's
/// object URL is never deferred in Blink or Gecko; Crane's media element
/// attaches no MediaSource. A lane beacon1 probe (2026-12-05,
/// tmp/probes/beacon1/b2): Chrome 157, Firefox 161 and Safari 27.0.1 fire
/// suspend at once for preload=none and do not delay the load event.
fn defersFetch(self: *InternalState, instance: *runtime.Instance) !bool {
    if (self.ignore_preload_none or !self.load.paused) return false;
    var preload = try get_preload(instance);
    defer preload.deinit(instance.ctx.allocator);
    if (!std.mem.eql(u8, preload.asSlice(), "none")) return false;
    // An element that will autoplay preloads as auto (Blink
    // EffectivePreloadType, Gecko UpdatePreloadAction): the autoplay
    // attribute, unless the sandbox stops autoplay (`autoplay`).
    if (try interfaces.Element.call_hasAttribute(instance, .initInterned("autoplay"))) return automaticFeaturesSandboxed(instance);
    return true;
}
fn delaysLoad(document: *runtime.Instance) bool {
    const registry = common.liveRegistry(document.ctx) orelse return false;
    for (registry.entries.toSlice()) |entry| {
        const instance: *runtime.Instance = @ptrCast(@alignCast(entry.instance));
        if (common.isMedia(instance) and common.documentOf(instance) == document and data(instance).load.delaying_load_event) return true;
    }
    return false;
}
fn attributeChanged(instance: *runtime.Instance, name: []const u8, old_value: ?[]const u8, value: ?[]const u8, namespace: ?[]const u8) void {
    if (namespace != null) return;
    if (std.mem.eql(u8, name, "loading")) {
        // HTML 4.8.11.2: "When the loading attribute's state is changed to
        // the Eager state": the lazy load resumption steps (5). A video's
        // poster lazy load resumption steps (6) are its own impl's
        // (HTMLVideoElement's step for the same attribute).
        if (isLazyValue(old_value) and !isLazyValue(value)) resumeLazyLoad(instance);
        return;
    }
    if (std.mem.eql(u8, name, "preload")) {
        // A preload attribute leaving the None state asks for a deferred
        // resource (Blink SetPlayerPreload -> StartDeferredLoad, Gecko
        // UpdatePreloadAction -> ResumeLoad).
        if (value == null or !std.ascii.eqlIgnoreCase(value.?, "none")) data(instance).askForResource();
        return;
    }
    if (!std.mem.eql(u8, name, "src") or value == null) return;
    const self = data(instance);
    // A new src is a load nobody asked for: preload=none defers it again
    // (Blink ParseAttribute: ignore_preload_none_ = false).
    self.ignore_preload_none = false;
    const url = if (value.?.len != 0) html.encoding_parse.encodingParseAndSerialize(instance, value.?) catch null else null;
    if (self.src_url) |old| self.load.allocator.free(old);
    self.src_url = url;
    loadAlgorithm(instance) catch self.cancel();
}

/// Whether a loading attribute value is in the Lazy state (missing and
/// invalid values are Eager).
fn isLazyValue(value: ?[]const u8) bool {
    return std.ascii.eqlIgnoreCase(value orelse return false, "lazy");
}

/// "Start intersection-observing a lazy loading element" for the element's
/// lazy load resumption steps, when it is connected; a disconnected one is
/// observed at its insertion (Blink HTMLMediaElement::InsertedInto ->
/// LazyMediaHelper::StartMonitoring). Out of memory: it resumes at once
/// rather than never.
fn observeLazy(instance: *runtime.Instance) void {
    const node = dom.instance_bridge.getNodeBase(instance) orelse return;
    if (!node.is_connected) return;
    const document = (interfaces.Node.get_ownerDocument(instance) catch null) orelse return;
    if (!dom.lazy_load_observer.startObservingFor(document, instance, .resume_steps, &resumeLazyLoad)) resumeLazyLoad(instance);
}

/// The media element's lazy load resumption steps (HTML 2.5.7 callback step
/// 7, 4.8.11.2 step 5, play() step 3): the deferred selection continues -
/// in a task, as Blink's LoadDeferredMediaIfNeeded posts it - and runs on
/// without the lazy check. Nothing when no steps are set.
fn resumeLazyLoad(instance: *runtime.Instance) void {
    const self = data(instance);
    if (!self.lazy_pending) return;
    // "Set the media element's lazy load resumption steps to null."
    self.lazy_pending = false;
    self.lazy_resumed = true;
    const generation = self.load.resumeLazy() orelse return;
    self.register() catch {
        self.cancel();
        return;
    };
    self.awaitSelection(generation) catch self.cancel();
}
fn child(instance: *runtime.Instance, first: bool) ?*runtime.Instance {
    return if (first) interfaces.Node.get_firstChild(instance) catch null else interfaces.Node.get_nextSibling(instance) catch null;
}
/// The track element child of `media` whose text track is `track`, if any.
fn trackElementOf(media: *runtime.Instance, track: *runtime.Instance) ?*runtime.Instance {
    var cursor = child(media, true);
    while (cursor) |node| : (cursor = child(node, false)) {
        if (!std.mem.eql(u8, node.vtable.name, "HTMLTrackElement")) continue;
        if ((interfaces.HTMLTrackElement.get_track(node) catch null) == track) return node;
    }
    return null;
}
fn parent(instance: *runtime.Instance) ?*runtime.Instance {
    return interfaces.Node.get_parentNode(instance) catch null;
}
fn isSource(instance: *runtime.Instance) bool {
    return std.mem.eql(u8, instance.vtable.name, "HTMLSourceElement");
}
fn firstSource(instance: *runtime.Instance) ?*runtime.Instance {
    var cursor = child(instance, true);
    while (cursor) |node| : (cursor = child(node, false)) if (isSource(node)) return node;
    return null;
}
fn setCursor(self: *InternalState, before: ?*runtime.Instance, after: ?*runtime.Instance) void {
    self.before = if (before) |node| same_object.Link.to(node) else null;
    self.after = if (after) |node| same_object.Link.to(node) else null;
    const instance = self.activity.instance orelse return;
    // traced-edges: leak-shape: the cursor's nodes are generation Links (same_object.Link answers gone once freed), so a lost edge never reads a freed source element
    if (before) |node| engine.traceChild(instance, node, .{ .name = "sourceBefore" }) else engine.forgetTracedChild(instance, .{ .name = "sourceBefore" });
    // traced-edges: leak-shape: the cursor's nodes are generation Links (same_object.Link answers gone once freed), so a lost edge never reads a freed source element
    if (after) |node| engine.traceChild(instance, node, .{ .name = "sourceAfter" }) else engine.forgetTracedChild(instance, .{ .name = "sourceAfter" });
}
/// The <source> the search loop would take next - the first one after the
/// pointer - without moving the pointer (nextSource moves it).
fn sourceAfterPointer(self: *InternalState) ?*runtime.Instance {
    const instance = self.activity.instance orelse return null;
    var cursor = if (self.before) |link| (if (link.isLive() and parent(link.instance) == instance) child(link.instance, false) else child(instance, true)) else child(instance, true);
    while (cursor) |node| : (cursor = child(node, false)) if (isSource(node)) return node;
    return null;
}
fn nextSource(self: *InternalState) ?*runtime.Instance {
    const instance = self.activity.instance orelse return null;
    var cursor = if (self.before) |link| (if (link.isLive() and parent(link.instance) == instance) child(link.instance, false) else child(instance, true)) else child(instance, true);
    while (cursor) |node| : (cursor = child(node, false)) {
        setCursor(self, node, child(node, false));
        if (isSource(node)) return node;
    }
    return null;
}
fn hasNullNamespaceSrc(instance: *runtime.Instance) bool {
    return interfaces.Element.call_hasAttributeNS(instance, null, .initInterned("src")) catch false;
}
fn pauseOnRemoveStable(context: *anyopaque, _: u64) void {
    const self: *InternalState = @ptrCast(@alignCast(context));
    const instance = self.activity.instance orelse return;
    const node = dom.instance_bridge.getNodeBase(instance) orelse return;
    // HTML 4.8.11.8 "When a media element is removed from a Document":
    // 2. If the media element is in a document, return.
    if (node.is_connected) return;
    // 3. Run the internal pause steps for the media element.
    self.internalPause() catch {};
}
fn inserted(node: *dom.NodeBase) void {
    const instance = dom.instance_bridge.getInstanceTyped(runtime.Instance, node) orelse return;
    // HTML 4.8.11.2 / 4.8.11.5: inserting a media element into a document does
    // not invoke resource selection (networkState stays NETWORK_EMPTY). A
    // deferred lazy one starts being intersection-observed.
    if (common.isMedia(instance)) {
        if (node.is_connected and data(instance).lazy_pending) observeLazy(instance);
        return;
    }
    const owner = parent(instance) orelse return;
    if (!common.isMedia(owner)) return;
    const self = data(owner);
    if (self.load.mode == .children) {
        const before = if (self.before) |link| (if (link.isLive()) link.instance else null) else null;
        if ((interfaces.Node.get_previousSibling(instance) catch null) == before) setCursor(self, before, instance);
    }
    if (!isSource(instance)) return;
    // HTML 4.8.2 <source> insertion steps + 4.8.11.5 children step 22.
    if (self.load.network == .empty and !hasNullNamespaceSrc(owner)) {
        self.selectLater() catch self.cancel();
    } else if (self.load.phase == .waiting and self.after != null) {
        self.resumeSelection() catch self.cancel();
    }
}
fn removed(node: *dom.NodeBase, old_parent: ?*dom.NodeBase) void {
    const instance = dom.instance_bridge.getInstanceTyped(runtime.Instance, node) orelse return;
    if (common.isMedia(instance)) {
        // HTML 4.8.11.8: when a media element is removed from a Document,
        // await a stable state; if still not in a document, run internal pause
        // steps (without cancelling the load or invoking resource selection).
        const was_in_doc = if (old_parent) |p| (p.is_connected or p.node_type == dom.NodeBase.DOCUMENT_NODE) else false;
        if (was_in_doc and !node.is_connected and instance.ctx.hasEngine()) {
            const self = data(instance);
            if ((!self.load.paused or self.load.can_autoplay) and !self.activity.hasStableFor(0, pauseOnRemoveStable)) {
                self.activity.stable(0, pauseOnRemoveStable) catch {};
            }
        }
        return;
    }
    const old = old_parent orelse return;
    const owner = dom.instance_bridge.getInstanceTyped(runtime.Instance, old) orelse return;
    if (!common.isMedia(owner)) return;
    // DOM passes the removed subtree's old ancestor to descendants; only a
    // direct child removed from this media element affects its pointer/candidate.
    if (parent(instance) != null) return;
    const self = data(owner);
    // HTML 4.8.11.5 children step 1: "If candidate is removed from the media
    // element, or moved out of it, then set candidate to null."
    if (self.candidate) |link| if (link.instance == instance) {
        self.candidate = null;
        engine.forgetTracedChild(owner, .{ .name = "sourceCandidate" });
    };
    if (self.before) |link| if (link.instance == instance) {
        const after = if (self.after) |a| (if (a.isLive() and parent(a.instance) == owner) a.instance else null) else null;
        const before = if (after) |a| interfaces.Node.get_previousSibling(a) catch null else interfaces.Node.get_lastChild(owner) catch null;
        setCursor(self, before, after);
        return;
    };
    if (self.after) |link| if (link.instance == instance) {
        const before = if (self.before) |b| (if (b.isLive()) b.instance else null) else null;
        setCursor(self, before, if (before) |b| child(b, false) else child(owner, true));
    };
}
fn moved(node: *dom.NodeBase, old_parent: ?*dom.NodeBase) void {
    const instance = dom.instance_bridge.getInstanceTyped(runtime.Instance, node) orelse return;
    const new_owner = parent(instance);
    const old_owner = if (old_parent) |old| dom.instance_bridge.getInstanceTyped(runtime.Instance, old) else null;
    if (old_owner) |old_media| if (common.isMedia(old_media)) {
        const old_self = data(old_media);
        // HTML 4.8.11.5 children step 1: moving candidate out of its media
        // element sets candidate to null.
        if (old_owner != new_owner) {
            if (old_self.candidate) |link| if (link.instance == instance) {
                old_self.candidate = null;
                engine.forgetTracedChild(old_media, .{ .name = "sourceCandidate" });
            };
        }
        if (old_self.before) |link| if (link.instance == instance) {
            const after = if (old_self.after) |a| (if (a.isLive() and parent(a.instance) == old_media) a.instance else null) else null;
            const before = if (after) |a| interfaces.Node.get_previousSibling(a) catch null else interfaces.Node.get_lastChild(old_media) catch null;
            setCursor(old_self, before, after);
        };
        if (old_self.after) |link| if (link.instance == instance) {
            const before = if (old_self.before) |b| (if (b.isLive() and parent(b.instance) == old_media) b.instance else null) else null;
            setCursor(old_self, before, if (before) |b| child(b, false) else child(old_media, true));
        };
    };
    if (new_owner) |owner| if (common.isMedia(owner)) {
        const self = data(owner);
        // HTML 4.8.11.5 children step 1: insertions/moves at pointer go after
        // pointer.
        if (self.load.mode == .children) {
            const before = if (self.before) |link| (if (link.isLive() and parent(link.instance) == owner) link.instance else null) else null;
            if ((interfaces.Node.get_previousSibling(instance) catch null) == before) setCursor(self, before, instance);
        }
        if (!isSource(instance)) return;
        // HTML 4.8.2 <source> moving steps + 4.8.11.5 children step 22.
        if (self.load.network == .empty and !hasNullNamespaceSrc(owner)) {
            self.selectLater() catch self.cancel();
        } else if (self.load.phase == .waiting and self.after != null) {
            self.resumeSelection() catch self.cancel();
        }
    };
}
fn stable(context: *anyopaque, generation: u64) void {
    const self: *InternalState = @ptrCast(@alignCast(context));
    if (generation != self.load.generation) return;
    selection(self) catch self.cancel();
}
fn selection(self: *InternalState) !void {
    const instance = self.activity.instance orelse return;
    const generation = self.load.generation;
    if (self.load.phase == .stable_state) {
        const sources: LoadState.Sources = .{ .provider_object = self.src_object != null, .src_attribute = hasNullNamespaceSrc(instance), .source_child = firstSource(instance) != null };
        const lazy = dom.lazy_load_observer.willLazyLoad(instance);
        // Lazy loading: with a resource to select (a mode other than none)
        // and the will lazy load element steps true, the rest from step 12
        // becomes the lazy load resumption steps (LoadState.deferLazy: the
        // ordering ruling, before NETWORK_LOADING and loadstart).
        if (lazy and !self.lazy_resumed and (sources.provider_object or sources.src_attribute or sources.source_child)) {
            if (self.load.deferLazy(generation)) {
                self.lazy_pending = true;
                if (!self.activity.playing) self.unregister();
                self.syncDelay();
                self.activity.sync();
                observeLazy(instance);
                return;
            }
        }
        // Step 4: only an Eager element (or one with scripting disabled)
        // delays the load event.
        const mode = self.load.select(generation, sources, !lazy) orelse return;
        self.syncDelay();
        if (mode == .none) {
            self.finish(generation);
            return;
        }
        try self.event("loadstart");
        switch (mode) {
            .object => {
                self.fail();
                return;
            },
            .attribute => {
                try self.candidateResult(try self.load.candidate(generation, .{ .url = self.src_url }));
                return;
            },
            .children => setCursor(self, null, child(instance, true)),
            .none => invariant.fail(@src(), "a load with no mode returned above"),
        }
    }
    if (self.load.mode != .children) return;
    const candidate = nextSource(self);
    if (self.load.phase == .next_candidate or self.load.phase == .waiting) {
        // Children step 24: the load event is delayed again only for the
        // Eager state (whatwg/html#12972).
        _ = self.load.nextCandidate(generation, candidate != null, !dom.lazy_load_observer.willLazyLoad(instance));
        self.syncDelay();
    } else if (candidate == null) {
        self.load.phase = .next_candidate;
        _ = self.load.nextCandidate(generation, false, true);
    }
    const source = candidate orelse {
        _ = try self.queue(.release_delay, null, null);
        return;
    };
    try engine.traceChildChecked(instance, source, .{ .name = "sourceCandidate" });
    self.candidate = same_object.Link.to(source);
    try self.candidateResult(try self.load.candidate(generation, try candidateOf(instance, self.load.allocator, source)));
}
/// Children steps 2-9's inputs for the <source> `source` of the media
/// element `instance`: its URL (null: none, empty or failure), whether its
/// media attribute matches, and whether its type names one the element
/// knows it cannot play.
fn candidateOf(instance: *runtime.Instance, allocator: std.mem.Allocator, source: *runtime.Instance) !LoadState.Candidate {
    var type_value = try interfaces.HTMLSourceElement.get_type(source);
    defer type_value.deinit(source.ctx.allocator);
    var unsupported = false;
    if (try @import("mimesniff").parseMimeType(allocator, type_value.asSlice())) |parsed| {
        var mime = parsed;
        defer mime.deinit();
        unsupported = (try call_canPlayType(instance, type_value)) == .__;
    }
    var media = try interfaces.HTMLSourceElement.get_media(source);
    defer media.deinit(source.ctx.allocator);
    var matches = true;
    if (media.len() != 0) if (common.globalOf(instance.ctx)) |window| {
        const query = try interfaces.Window.call_matchMedia(window, media);
        defer query.releaseIfUnwrapped(runtime.SlabAllocator.generationOf(query));
        matches = try interfaces.MediaQueryList.get_matches(query);
    };
    return .{ .url = hooks.sourceURL(source), .media_matches = matches, .known_unsupported_type = unsupported };
}
/// Whether a <source> after the pointer could be the next candidate: a URL
/// (a non-empty src that parses), media that matches, and no type the
/// element cannot play - the checks Blink's and WebKit's
/// SelectNextSourceChild make, here without moving the pointer or queueing
/// any event (their InvalidURLAction kDoNothing / DoNothing). A check that
/// cannot be made answers yes: the search then goes on, as HTML's does.
fn havePotentialSourceChild(self: *InternalState) bool {
    const instance = self.activity.instance orelse return true;
    var cursor = sourceAfterPointer(self);
    while (cursor) |node| : (cursor = child(node, false)) {
        if (!isSource(node)) continue;
        const input = candidateOf(instance, self.load.allocator, node) catch return true;
        const url = input.url orelse continue;
        if (url.len != 0 and input.media_matches and !input.known_unsupported_type) return true;
    }
    return false;
}
fn runTask(context: *anyopaque, task: *common.Task) void {
    const self: *InternalState = @ptrCast(@alignCast(context));
    const kind: Kind = @fromBackingInt(@intCast(task.kind));
    // Track list membership is independent of the current media resource.
    if (kind == .track_event) {
        if (task.event) |event| event.dispatch();
        return;
    }
    if (kind == .select_tracks) {
        selectTracks(self) catch {};
        return;
    }
    if (kind == .track_change) {
        self.tracks.takeChange();
        if (task.event) |event| event.dispatch();
        return;
    }
    if (task.generation != self.load.generation) return;
    const instance = self.activity.instance orelse return;
    switch (kind) {
        .track_event, .select_tracks, .track_change => invariant.fail(@src(), "the track tasks returned above"),
        .progress_tick => {
            if (self.activity.fetching and self.progress.takeProgress()) {
                self.load.set(.stalled, false);
                if (task.event) |event| event.dispatch();
            }
        },
        .stalled => {
            if (self.activity.fetching and self.progress.takeStalled()) {
                self.load.set(.stalled, true);
                if (task.event) |event| event.dispatch();
            }
        },
        .fatal_network, .fatal_decode => {
            const code: hooks.ErrorCode = if (kind == .fatal_network) .network else .decode;
            self.load.fatalFailure(task.generation, if (kind == .fatal_network) .network else .decode);
            self.syncDelay();
            const object = hooks.createError(instance.ctx, code) catch {
                self.cancel();
                return;
            };
            // Kept only once the edge is drawn (lane traceerr1).
            self.error_edge.hold(instance, object) catch {
                runtime.gc.releaseOwned(object);
                self.cancel();
                return;
            };
            self.error_object = object;
            if (task.event) |event| event.dispatch();
            self.finish(task.generation);
        },
        .event => if (task.event) |event| event.dispatch(),
        // Resource selection's synchronous section (awaitSelection).
        .select => {
            // Running: no longer pending (awaitSelection's scan).
            task.cancelled = true;
            selection(self) catch self.cancel();
        },
        .read => {
            self.read_queued = false;
            self.read() catch self.fail();
        },
        .failure => {
            if (!self.load.runDedicatedFailure(task.generation)) return;
            if (self.error_object == null) {
                const error_object = hooks.createError(instance.ctx, .source_not_supported) catch {
                    self.cancel();
                    return;
                };
                // Kept only once the edge is drawn (lane traceerr1).
                self.error_edge.hold(instance, error_object) catch {
                    runtime.gc.releaseOwned(error_object);
                    self.cancel();
                    return;
                };
                self.error_object = error_object;
            }
            if (task.event) |event| event.dispatch();
            task.rejectPromises("NotSupportedError");
            self.finish(task.generation);
        },
        .next_source => {
            if (task.event) |event| event.dispatch();
            if (task.generation == self.load.generation) {
                // Children steps 10–11: the error task kept the failed source
                // through script; selection now needs only its list position.
                // A removed candidate must not stay alive while we wait.
                self.candidate = null;
                engine.forgetTracedChild(instance, .{ .name = "sourceCandidate" });
                // With an event loop, fail() queued the selection task already.
                // A selection already waiting (fail()'s Chrome + Safari
                // shortcut) stays waiting.
                if (!self.hasEventLoop() and self.load.phase != .waiting) self.awaitSelection(task.generation) catch self.cancel();
            }
        },
        .release_delay => {
            // Children step 20 changes only the delay flag. A new source may
            // have resumed this generation before the queued task runs; it
            // must not terminate that fetch or remove its live registration.
            self.load.endLoadDelay(task.generation);
            self.syncDelay();
            if (self.load.phase == .waiting and !self.activity.fetching) self.unregister();
            self.activity.sync();
        },
        .deferred_release => {
            // Resource fetch step 6, substep 1.3's task: the load event is no
            // longer delayed. Substep 1.4 ends with it; a request for the
            // resource that came meanwhile starts the fetch now. Otherwise
            // the element waits (substep 1.5) with nothing in flight, out of
            // the live registry, as a lazy one does.
            if (self.load.phase != .fetch_deferred) return;
            self.load.endLoadDelay(task.generation);
            self.syncDelay();
            self.deferred_released = true;
            if (self.deferred_asked) {
                self.deferred_asked = false;
                self.resumeDeferredFetch();
            } else if (!self.activity.playing) self.unregister();
            self.activity.sync();
        },
        .pause => {
            // Internal pause steps 2.3: timeupdate, pause, then the promises'
            // rejection - one task.
            fire(instance, "timeupdate");
            if (task.event) |event| event.dispatch();
            task.rejectPromises("AbortError");
        },
        .playing => {
            // Notify about playing, step 2: playing, then resolve.
            if (task.event) |event| event.dispatch();
            task.resolvePromises();
        },
        .resolve_play => task.resolvePromises(),
        .reached_end => {
            // Reaching the end, step 3.
            fire(instance, "timeupdate");
            if (self.load.endedPlayback(self.looping()) and self.load.playback_rate >= 0 and !self.load.paused) {
                self.load.set(.paused, true);
                self.syncClock();
                fire(instance, "pause");
                rejectPending(self, "AbortError") catch {};
            }
            fire(instance, "ended");
        },
    }
}

/// Fire a trusted event made now, inside a running task.
fn fire(instance: *runtime.Instance, name: []const u8) void {
    const event = common.Event.init(instance, name) catch return;
    defer event.deinit();
    event.dispatch();
}

/// HTML 4.8.11.5 load(): "1. Let resumptionSteps be the media element's lazy
/// load resumption steps. 2. If resumptionSteps is not null: set them to
/// null; invoke resumptionSteps. 3. Run the media element load algorithm."
/// The load algorithm aborts what step 2 resumed at once and defers again
/// while the element is lazy (whatwg/html#12975; Chrome 158 does the same:
/// no load); invoking the steps would start a selection the algorithm's
/// steps 3-5 then throw away, so step 2 only clears them - the same events
/// (abort, emptied) and no fetch.
pub fn call_load(instance: *runtime.Instance) anyerror!void {
    const self = data(instance);
    self.lazy_pending = false;
    // An explicit load() asks for the resource (`defersFetch`).
    self.ignore_preload_none = true;
    try loadAlgorithm(instance);
}

/// HTML 4.8.11.5 "the media element load algorithm".
fn loadAlgorithm(instance: *runtime.Instance) anyerror!void {
    const self = data(instance);
    // A new load is lazy again until resumed (Blink InvokeLoadAlgorithm:
    // lazy_media_load_state_ = kNone).
    self.lazy_pending = false;
    self.lazy_resumed = false;
    self.stopClock();
    self.official_fresh = false;
    // Load steps 1–5: settle queued play outcomes before invalidating tasks.
    self.activity.discardTasks(true);
    self.endFetch();
    self.unregister();
    const reset = self.load.beginLoad();
    // Step 7.5's readyState back to HAVE_NOTHING unsets every cue's active
    // flag (4.8.11.11.1), as Blink's CueTimeline::OnReadyStateReset does.
    if (reset.forget_tracks) self.deactivateCues();
    self.syncDelay();
    self.error_object = null;
    self.error_edge.release(instance);
    setCursor(self, null, null);
    self.candidate = null;
    engine.forgetTracedChild(instance, .{ .name = "sourceCandidate" });
    // Steps 6–10: old resource event order, then the stable selection section.
    if (reset.queue_abort) try self.event("abort");
    if (reset.queue_emptied) try self.event("emptied");
    if (reset.reject_play_with_abort) try rejectPending(self, "AbortError");
    if (reset.queue_timeupdate) try self.event("timeupdate");
    if (reset.queue_ratechange) try self.event("ratechange");
    try self.register();
    self.delayUntilSelection();
    try self.awaitSelection(reset.generation);
}
fn rejectPending(self: *InternalState, name: []const u8) !void {
    const exception = try engine.createDOMException(self.activity.instance.?.ctx, name, "");
    defer exception.release();
    for (self.pending_play.items) |*promise| {
        engine.rejectPromise(promise, exception.value) catch {};
        engine.releasePromiseCapability(promise);
    }
    self.pending_play.clearRetainingCapacity();
}
pub fn call_play(instance: *runtime.Instance) anyerror!runtime.JSValue {
    const self = data(instance);
    // Step 2: the dedicated media source failure steps ran.
    if (self.load.error_code == .source_not_supported) {
        const exception = try engine.createDOMException(instance.ctx, "NotSupportedError", "");
        defer exception.release();
        return (try engine.createRejectedPromise(instance.ctx, exception.value)).take();
    }
    // Step 3: "Let resumptionSteps be the media element's lazy load
    // resumption steps. If resumptionSteps is not null: set them to null;
    // invoke resumptionSteps." Integrator ruling (lane blk9, 2026-11-28
    // 7:51 AM ET), golden rule 2's lag case: play() takes precedence over
    // loading=lazy by a deliberate revision during whatwg/html#11980 (the
    // editor's #12975: "play() doesn't have this problem"); Chrome 158, the
    // only shipper, implemented before it and resumes only from the loading
    // attribute and its intersection helper (html_media_element.cc:
    // LoadDeferredMediaIfNeeded's call sites); Firefox and Safari ship no
    // lazy media yet (positive positions).
    resumeLazyLoad(instance);
    // Step 5: a new promise in the list of pending play promises.
    var promise = try engine.createPromise(instance.ctx);
    errdefer engine.releasePromiseCapability(&promise);
    const result = try engine.retainValue(instance.ctx, promise.promiseValue().?);
    errdefer result.release();
    try self.pending_play.append(self.load.allocator, promise);
    // Step 6: the internal play steps.
    self.advanceClock();
    const loop = self.looping();
    const steps = self.load.play(loop);
    if (steps.select) self.selectLater() catch self.cancel();
    // Step 2's seek sets the position now; the rest of it runs in parallel
    // (seek step 5), so its events and ready-state change follow step 3's.
    if (steps.seek_to_start) {
        _ = self.load.beginSeek(0);
        self.holdOfficial();
    }
    // Internal play steps 3.2: the show poster flag was set; time marches on.
    if (steps.time_marches_on) self.timeMarchesOn(false);
    if (steps.play_event) self.event("play") catch self.cancel();
    if (steps.waiting) self.event("waiting") catch self.cancel();
    if (steps.notify_playing) self.notifyPlaying() catch self.cancel();
    if (steps.resolve_pending) self.activity.queueResolve(@backingInt(Kind.resolve_play), self.load.generation, null, &self.pending_play) catch self.cancel();
    if (steps.seek_to_start) self.seekInParallel() catch self.cancel();
    // play() asks for the resource: a deferred fetch starts, and later loads
    // are not deferred (Blink PlayInternal -> SetIgnorePreloadNone).
    self.ignore_preload_none = true;
    self.askForResource();
    self.syncClock();
    return result.take();
}
pub fn call_pause(instance: *runtime.Instance) anyerror!void {
    const self = data(instance);
    if (self.load.network == .empty) try self.selectLater();
    try self.internalPause();
}
pub fn call_canPlayType(instance: *runtime.Instance, mime: runtime.DOMString) anyerror!enums.CanPlayTypeResult {
    return switch (backend.canPlayType(instance.ctx, mime.asSlice())) {
        .unsupported => .__,
        .maybe => ._maybe_,
        .probably => ._probably_,
    };
}
pub fn get_error(instance: *runtime.Instance) anyerror!?*runtime.Instance {
    return data(instance).error_object;
}
pub fn get_currentSrc(instance: *runtime.Instance) anyerror!runtime.USVString {
    return instance.ctx.allocator.dupe(u8, data(instance).load.currentSrc());
}
pub fn get_networkState(instance: *runtime.Instance) anyerror!u16 {
    return @backingInt(data(instance).load.network);
}
pub fn get_readyState(instance: *runtime.Instance) anyerror!u16 {
    return @backingInt(data(instance).load.ready);
}
pub fn get_paused(instance: *runtime.Instance) anyerror!bool {
    return data(instance).load.paused;
}
pub fn get_seeking(instance: *runtime.Instance) anyerror!bool {
    return data(instance).load.seeking;
}
/// True when playback has ended in the forwards direction (4.8.11.8).
pub fn get_ended(instance: *runtime.Instance) anyerror!bool {
    const self = data(instance);
    self.advanceClock();
    return self.load.playback_rate >= 0 and self.load.endedPlayback(self.looping());
}
pub fn get_duration(instance: *runtime.Instance) anyerror!f64 {
    return data(instance).load.duration;
}
/// The official playback position (4.8.11.6), or the default playback start
/// position with no media data. While playing, the official position is the
/// clock's position at the first read in a task, kept until the next stable
/// state, as Chromium does (official_playback_position_needs_update_).
pub fn get_currentTime(instance: *runtime.Instance) anyerror!f64 {
    const self = data(instance);
    const load = &self.load;
    if (load.ready == .nothing) return load.default_start_position;
    if (self.clock_anchor != null and !self.official_fresh) {
        self.advanceClock();
        load.official_position = load.position;
        if (self.clock_anchor != null) self.holdOfficial();
    }
    return load.official_position;
}
/// Setting currentTime: the default playback start position with no media
/// data; otherwise the official playback position, and a seek (4.8.11.6).
pub fn set_currentTime(instance: *runtime.Instance, value: f64) anyerror!void {
    const self = data(instance);
    if (self.load.ready == .nothing) {
        self.load.default_start_position = value;
        return;
    }
    self.load.official_position = value;
    try self.seek(value);
}
pub fn get_buffered(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.TimeRanges.init(instance.ctx.allocator, instance.ctx);
}
pub fn get_seekable(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.TimeRanges.init(instance.ctx.allocator, instance.ctx);
}
pub fn get_played(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.TimeRanges.init(instance.ctx.allocator, instance.ctx);
}
pub fn get_volume(instance: *runtime.Instance) anyerror!f64 {
    return data(instance).volume;
}
pub fn set_volume(instance: *runtime.Instance, value: f64) anyerror!void {
    if (value < 0 or value > 1) return error.IndexSizeError;
    const self = data(instance);
    if (self.volume == value) return;
    self.volume = value;
    try self.event("volumechange");
}
pub fn get_muted(instance: *runtime.Instance) anyerror!bool {
    return data(instance).muted orelse try interfaces.HTMLMediaElement.get_defaultMuted(instance);
}
pub fn set_muted(instance: *runtime.Instance, value: bool) anyerror!void {
    const previous = try get_muted(instance);
    data(instance).muted = value;
    if (previous != value) {
        dom.style.dynamicStateChanged(instance);
        try data(instance).event("volumechange");
    }
}
pub fn get_defaultPlaybackRate(instance: *runtime.Instance) anyerror!f64 {
    return data(instance).load.default_playback_rate;
}
pub fn set_defaultPlaybackRate(instance: *runtime.Instance, value: f64) anyerror!void {
    if (data(instance).load.default_playback_rate == value) return;
    data(instance).load.default_playback_rate = value;
    try data(instance).event("ratechange");
}
pub fn get_playbackRate(instance: *runtime.Instance) anyerror!f64 {
    return data(instance).load.playback_rate;
}
pub fn set_playbackRate(instance: *runtime.Instance, value: f64) anyerror!void {
    const self = data(instance);
    if (self.load.playback_rate == value) return;
    // The position so far moved at the old rate.
    self.advanceClock();
    self.load.playback_rate = value;
    try self.event("ratechange");
    if (self.clock_anchor != null) {
        // The end comes at another time now.
        self.clock_timer.cancel();
    }
    self.syncClock();
}
pub fn get_preservesPitch(instance: *runtime.Instance) anyerror!bool {
    return data(instance).preserves_pitch;
}
pub fn set_preservesPitch(instance: *runtime.Instance, value: bool) anyerror!void {
    data(instance).preserves_pitch = value;
}
pub fn get_srcObject(instance: *runtime.Instance) anyerror!?typedefs.MediaProvider {
    return data(instance).src_object;
}
pub fn set_srcObject(instance: *runtime.Instance, value: ?typedefs.MediaProvider) anyerror!void {
    const self = data(instance);
    // The edge first (lane traceerr1): a provider the element names with no
    // edge would be freed by a collection once script let it go.
    if (value) |provider| {
        const object = switch (provider) {
            inline else => |object| object,
        };
        try self.object_edge.hold(instance, object);
    } else self.object_edge.release(instance);
    self.src_object = value;
    // "...and then invoke the element's media element load algorithm."
    try loadAlgorithm(instance);
}
pub fn get_crossOrigin(instance: *runtime.Instance) anyerror!?runtime.DOMString {
    var value = (try interfaces.Element.call_getAttribute(instance, .initInterned("crossorigin"))) orelse return null;
    defer value.deinit(instance.ctx.allocator);
    return .initInterned(if (std.ascii.eqlIgnoreCase(value.asSlice(), "use-credentials")) "use-credentials" else "anonymous");
}
pub fn set_crossOrigin(instance: *runtime.Instance, value: ?runtime.DOMString) anyerror!void {
    if (value) |text| try interfaces.Element.call_setAttribute(instance, .initInterned("crossorigin"), .{ .domstring = text }) else try interfaces.Element.call_removeAttribute(instance, .initInterned("crossorigin"));
}
pub fn get_preload(instance: *runtime.Instance) anyerror!runtime.DOMString {
    var value = (try interfaces.Element.call_getAttribute(instance, .initInterned("preload"))) orelse return .initInterned("metadata");
    defer value.deinit(instance.ctx.allocator);
    if (std.ascii.eqlIgnoreCase(value.asSlice(), "none")) return .initInterned("none");
    if (std.ascii.eqlIgnoreCase(value.asSlice(), "metadata")) return .initInterned("metadata");
    return .initInterned("auto");
}
pub fn set_preload(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
    try interfaces.Element.call_setAttribute(instance, .initInterned("preload"), .{ .domstring = value });
}
/// fastSeek: a seek with the approximate-for-speed flag; every position of a
/// held resource is as fast as any other, so it is the exact seek.
pub fn call_fastSeek(instance: *runtime.Instance, time: f64) anyerror!void {
    if (data(instance).load.ready == .nothing) return;
    try data(instance).seek(time);
}

pub fn get_audioTracks(instance: *runtime.Instance) anyerror!*runtime.Instance {
    _ = instance;
    return error.NotImplemented;
}

pub fn get_videoTracks(instance: *runtime.Instance) anyerror!*runtime.Instance {
    _ = instance;
    return error.NotImplemented;
}

pub fn get_textTracks(instance: *runtime.Instance) anyerror!*runtime.Instance {
    const self = data(instance);
    const made_now = self.text_tracks == null;
    if (made_now) {
        const list = try hooks.createTextTrackList(instance.ctx);
        self.text_tracks = list;
        self.tracks_keep.made(list);
    }
    const list = self.text_tracks.?;
    self.tracks_keep.handOut(instance, list, .{ .name = "textTracks" }) catch |err| {
        // The hand-out's edge could not be drawn (its wrap ran out of memory;
        // engine.traceChildChecked leaves the list unwrapped). A list made in
        // this call is forgotten and freed whole: left, it was named by the
        // element and freed by nothing - the teardown's sever frees no list
        // (lane keptchild1, queue 116; traceerr1's rule, draw the edge before
        // the owner names the child). One made earlier stays the element's,
        // and the next read hands it out again.
        if (made_now) {
            self.text_tracks = null;
            self.tracks_keep = .{};
            runtime.gc.releaseOwned(list);
        }
        return err;
    };
    return list;
}

pub fn get_sinkId(instance: *runtime.Instance) anyerror!runtime.DOMString {
    _ = instance;
    return error.NotImplemented;
}

pub fn get_remote(instance: *runtime.Instance) anyerror!*runtime.Instance {
    _ = instance;
    return error.NotImplemented;
}

pub fn get_disableRemotePlayback(instance: *runtime.Instance) anyerror!bool {
    _ = instance;
    return error.NotImplemented;
}

pub fn get_mediaKeys(instance: *runtime.Instance) anyerror!?*runtime.Instance {
    _ = instance;
    return null;
}

pub fn set_disableRemotePlayback(instance: *runtime.Instance, value: bool) anyerror!void {
    _ = instance;
    _ = value;
    return error.NotImplemented;
}

pub fn call_setSinkId(instance: *runtime.Instance, sinkId: runtime.DOMString) anyerror!runtime.JSValue {
    _ = instance;
    _ = sinkId;
    return error.NotImplemented;
}

pub fn call_setMediaKeys(instance: *runtime.Instance, mediaKeys: ?*runtime.Instance) anyerror!runtime.JSValue {
    _ = instance;
    _ = mediaKeys;
    return error.NotImplemented;
}

pub fn call_captureStream(instance: *runtime.Instance) anyerror!*runtime.Instance {
    _ = instance;
    return error.NotImplemented;
}

pub fn call_getStartDate(instance: *runtime.Instance) anyerror!runtime.JSValue {
    _ = instance;
    return error.NotImplemented;
}

/// HTML 4.8.11.11.5, addTextTrack steps 1–4.
pub fn call_addTextTrack(instance: *runtime.Instance, kind: enums.TextTrackKind, label: webidl.Opt(runtime.DOMString), language: webidl.Opt(runtime.DOMString)) anyerror!*runtime.Instance {
    // Step 1: create the loaded, hidden track with an initially empty cue list.
    const track = try hooks.createTrackElementTrack(instance.ctx, @fromBackingInt(@intCast(@backingInt(kind))), label.getOrDefault(.initEmpty()), language.getOrDefault(.initEmpty()), .initEmpty());
    const generation = runtime.SlabAllocator.generationOf(track);
    errdefer if (instance.ctx.hasEngine()) track.releaseIfUnwrapped(generation) else interfaces.TextTrack.deinit(track);
    hooks.setTrackReadiness(track, .loaded);
    try interfaces.TextTrack.set_mode(track, ._hidden_);

    // Step 2: the existing list owner traces its members, as Blink's
    // HTMLMediaElement::addTextTrack / TextTrackList::Append do.
    // https://github.com/chromium/chromium/blob/main/third_party/blink/renderer/core/html/media/html_media_element.cc
    const list = try interfaces.HTMLMediaElement.get_textTracks(instance);
    try hooks.appendTextTrack(list, track);
    // The track hears its mode changes reach this element's pending text
    // track change notification (track-change-event.html).
    hooks.linkTrackMedia(track, instance);

    // Step 3: queue the TrackEvent through the existing media task holder.
    // Script-created tracks survive load(), so the event is resource-independent.
    if (instance.ctx.hasEngine()) try data(instance).activity.queueTrack(@backingInt(Kind.track_event), 0, list, "addtrack", track);

    // Step 4.
    return track;
}

fn severList(_: *runtime.Instance) void {}
fn trackParentChanged(element: *runtime.Instance, old_parent: ?*runtime.Instance, new_parent: ?*runtime.Instance) void {
    const was_media = if (old_parent) |old| common.isMedia(old) else false;
    const is_media = if (new_parent) |new| common.isMedia(new) else false;
    if (!was_media and !is_media) return;
    const track = interfaces.HTMLTrackElement.get_track(element) catch return;
    if (old_parent) |old| if (common.isMedia(old)) {
        const list = get_textTracks(old) catch return;
        hooks.removeTextTrack(list, track);
        hooks.linkTrackMedia(track, null);
        if (old.ctx.hasEngine()) data(old).activity.queueTrack(@backingInt(Kind.track_event), 0, list, "removetrack", track) catch {};
    };
    if (new_parent) |media| if (common.isMedia(media)) {
        const list = get_textTracks(media) catch return;
        appendInTreeOrder(media, list, track) catch return;
        hooks.linkTrackMedia(track, media);
        // Sourcing out-of-band tracks: selection task precedes addtrack.
        if (media.ctx.hasEngine()) {
            data(media).activity.queueIndependent(@backingInt(Kind.select_tracks), null, null) catch {};
            data(media).activity.queueTrack(@backingInt(Kind.track_event), 0, list, "addtrack", track) catch {};
        }
    };
}
fn appendInTreeOrder(media: *runtime.Instance, list: *runtime.Instance, added: *runtime.Instance) !void {
    // The list starts with child-track order; script-created tracks follow it.
    // Temporary holds protect every existing track across removal of its edge.
    const Held = struct { track: *runtime.Instance, hold: ?engine.Owned };
    var old: std.ArrayList(Held) = .empty;
    defer {
        for (old.items) |item| if (item.hold) |hold| hold.release();
        old.deinit(media.ctx.allocator);
    }
    const length = try interfaces.TextTrackList.get_length(list);
    try old.ensureTotalCapacity(media.ctx.allocator, length);
    for (0..length) |index| {
        const track = try interfaces.TextTrackList.call_getter(list, @intCast(index));
        const hold = if (media.ctx.hasEngine()) try engine.retainValue(media.ctx, .{ .instance = track }) else null;
        old.appendAssumeCapacity(.{ .track = track, .hold = hold });
    }
    for (old.items) |item| hooks.removeTextTrack(list, item.track);
    var cursor = child(media, true);
    while (cursor) |node| : (cursor = child(node, false)) if (std.mem.eql(u8, node.vtable.name, "HTMLTrackElement")) {
        try hooks.appendTextTrack(list, try interfaces.HTMLTrackElement.get_track(node));
    };
    try hooks.appendTextTrack(list, added);
    for (old.items) |item| try hooks.appendTextTrack(list, item.track);
}
/// A text track in this element's list of text tracks changed its mode
/// (HTML 4.8.11.11.1).
fn trackModeChanged(media: *runtime.Instance) void {
    const self = data(media);
    if (!media.ctx.hasEngine()) return;
    const list = get_textTracks(media) catch return;
    // Steps 1–3: one notification until its task clears the flag.
    if (self.tracks.requestChange()) {
        self.activity.queueIndependent(@backingInt(Kind.track_change), list, "change") catch {
            self.tracks.takeChange();
        };
    }
    // Step 4: "If the media element's show poster flag is not set, run the
    // time marches on steps."
    if (!self.load.show_poster) self.timeMarchesOn(false);
}
/// The cues of this element's text tracks changed (HTML 4.8.11.8):
/// newly introduced cues join their list - and "when a media element's list
/// of newly introduced cues has new cues added while the media element's
/// show poster flag is not set, then the user agent must run the time
/// marches on steps" - and a cue or track leaving, or a cue's new times
/// (TextTrackCue startTime/endTime), run them when the flag is not set.
fn cuesChanged(media: *runtime.Instance, change: hooks.CueChange) void {
    const self = data(media);
    if (!media.ctx.hasEngine()) return;
    var added = false;
    switch (change) {
        .cue_added => |cue| {
            self.newly_introduced.append(self.load.allocator, same_object.Link.to(cue)) catch return;
            added = true;
        },
        .cues_added => |cues| for (cues) |cue| {
            self.newly_introduced.append(self.load.allocator, same_object.Link.to(cue)) catch return;
            added = true;
        },
        .track_added => |track| {
            const cues = hooks.trackCueList(track) orelse return;
            for (hooks.cueListItems(cues)) |entry| {
                self.newly_introduced.append(self.load.allocator, entry.link) catch return;
                added = true;
            }
        },
        .cue_removed, .track_removed, .cue_times => added = true,
    }
    if (added and !self.load.show_poster) self.timeMarchesOn(false);
}
fn selectTracks(self: *InternalState) !void {
    if (self.tracks.blocked_on_parser or self.tracks.automatic_selected) return;
    const media = self.activity.instance orelse return;
    const list = try get_textTracks(media);
    const length = try interfaces.TextTrackList.get_length(list);
    // Honor user preferences steps 1–2. The host has no preference configured;
    // the spec's default-attribute branch chooses the first disabled default.
    for (0..2) |group| {
        var showing = false;
        for (0..length) |index| {
            const track = try interfaces.TextTrackList.call_getter(list, @intCast(index));
            const kind = try interfaces.TextTrack.get_kind(track);
            const matches = if (group == 0) kind == ._subtitles_ or kind == ._captions_ else kind == ._descriptions_;
            if (matches and (try interfaces.TextTrack.get_mode(track)) == ._showing_) showing = true;
        }
        if (showing) continue;
        var cursor = child(media, true);
        while (cursor) |node| : (cursor = child(node, false)) if (std.mem.eql(u8, node.vtable.name, "HTMLTrackElement")) {
            const track = try interfaces.HTMLTrackElement.get_track(node);
            const kind = try interfaces.TextTrack.get_kind(track);
            const matches = if (group == 0) kind == ._subtitles_ or kind == ._captions_ else kind == ._descriptions_;
            if (matches and (try interfaces.TextTrack.get_mode(track)) == ._disabled_ and (try interfaces.HTMLTrackElement.get_default(node))) {
                try interfaces.TextTrack.set_mode(track, ._showing_);
                break;
            }
        };
    }
    // Step 3: default chapter and metadata tracks are all enabled, hidden.
    var cursor = child(media, true);
    while (cursor) |node| : (cursor = child(node, false)) if (std.mem.eql(u8, node.vtable.name, "HTMLTrackElement")) {
        const track = try interfaces.HTMLTrackElement.get_track(node);
        const kind = try interfaces.TextTrack.get_kind(track);
        if ((kind == ._chapters_ or kind == ._metadata_) and (try interfaces.TextTrack.get_mode(track)) == ._disabled_ and (try interfaces.HTMLTrackElement.get_default(node))) try interfaces.TextTrack.set_mode(track, ._hidden_);
    };
    self.tracks.automatic_selected = true; // Step 4. Parser integration is deferred (Q19).
}

/// Getter for loading: HTML 4.8.11.2 - the IDL attribute reflects the
/// loading content attribute, limited to only known values ("lazy",
/// "eager"); its missing and invalid value defaults are both Eager.
/// Spec: https://html.spec.whatwg.org/multipage/media.html#dom-media-loading
pub fn get_loading(instance: *runtime.Instance) anyerror!runtime.DOMString {
    return dom.reflection.getEnumerated(runtime.DOMString, instance, .{
        .name = "loading",
        .keywords = &.{ "eager", "lazy" },
        .missing = "eager",
        .invalid = "eager",
    });
}

/// Setter for loading: reflection sets the content attribute.
pub fn set_loading(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
    try dom.reflection.set(runtime.DOMString, instance, .{ .name = "loading" }, value);
}
