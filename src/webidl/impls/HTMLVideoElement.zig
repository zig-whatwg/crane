//! Implementation for HTMLVideoElement interface

const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const callbacks = @import("callbacks");
const dom = @import("dom");
const HTMLVideoElement = interfaces.HTMLVideoElement;
const images = dom.style.engine.available_images;

pub const State = HTMLVideoElement.State;

pub const ImplError = error{
    NotImplemented,
};

/// The element's poster frame fetch, made the first time it has a poster
/// (`determinePosterFrame`): a video with none keeps no state.
pub const InternalState = struct {
    poster: ?*images.Loader = null,
    /// HTML 4.8.9's poster lazy load resumption steps are set: the poster
    /// fetch waits for the lazy load intersection observer (or the loading
    /// attribute turning Eager). The rest of the algorithm, from "Fetch",
    /// reads the poster attribute again when it runs: a change to it runs
    /// the algorithm anew (step 1 aborts this instance), so the value then
    /// is the value now.
    lazy_poster: bool = false,

    pub fn deinit(self: *InternalState) void {
        const loader = self.poster;
        self.poster = null;
        if (loader) |value| value.destroy();
    }
};
const Registry = runtime.InstanceRegistry(.html_video_element, InternalState);

pub fn installHooks() void {
    // A namespace-wide poster step: "video"'s own element steps are
    // HTMLMediaElement's (its src), which one element entry would replace.
    dom.attribute_change_steps.installForAttribute("http://www.w3.org/1999/xhtml", "poster", .{ .change = &posterChangeSteps });
    // HTML 4.8.11.2 step 6: the loading attribute turning Eager runs a
    // video's poster lazy load resumption steps (the media element's own
    // steps, 1-5, are HTMLMediaElement's).
    dom.attribute_change_steps.installForAttribute("http://www.w3.org/1999/xhtml", "loading", .{ .change = &loadingChangeSteps });
    dom.orphan_states.installRegistrySweep(Registry);
    dom.document_fetches.install(.{ .discard = discardRealm, .prepare_abort = prepareAbort, .abort = abortDocument });
    // A video whose poster waits on lazy loading is observed once it is
    // connected (Blink HTMLMediaElement::InsertedInto: StartMonitoring for
    // a deferred element); the observer drops a removed one.
    dom.mutation.registerInsertionStepsCallback(insertionSteps) catch {};
}

fn loadingChangeSteps(instance: *runtime.Instance, _: []const u8, old_value: ?[]const u8, value: ?[]const u8, namespace: ?[]const u8) void {
    if (namespace != null) return;
    const data = dom.element_data.of(instance) orelse return;
    if (!std.mem.eql(u8, data.localName(), "video")) return;
    const was_lazy = if (old_value) |v| std.ascii.eqlIgnoreCase(v, "lazy") else false;
    const is_lazy = if (value) |v| std.ascii.eqlIgnoreCase(v, "lazy") else false;
    if (was_lazy and !is_lazy) resumePoster(instance);
}

fn insertionSteps(node: *dom.NodeBase) void {
    if (node.node_type != dom.NodeBase.ELEMENT_NODE or !node.is_connected) return;
    const instance = dom.instance_bridge.getInstanceTyped(runtime.Instance, node) orelse return;
    const internal = Registry.get(instance) orelse return;
    if (!internal.lazy_poster) return;
    observePoster(instance);
}

/// "Start intersection-observing a lazy loading element" for the poster's
/// resumption steps, when the video is connected (a disconnected one is
/// observed at its insertion).
fn observePoster(instance: *runtime.Instance) void {
    const node = dom.instance_bridge.getNodeBase(instance) orelse return;
    if (!node.is_connected) return;
    const document = (interfaces.Node.get_ownerDocument(instance) catch null) orelse return;
    // Out of memory: the poster is fetched at once rather than never.
    if (!dom.lazy_load_observer.startObservingFor(document, instance, .poster_steps, &resumePoster)) resumePoster(instance);
}

/// The video's poster lazy load resumption steps, invoked by the lazy load
/// intersection observer's callback (HTML 2.5.7 step 8) or by the loading
/// attribute turning Eager (4.8.11.2 step 6): the rest of "determine the
/// poster frame" from "Fetch" - nothing when no steps are set.
fn resumePoster(instance: *runtime.Instance) void {
    const internal = Registry.get(instance) orelse return;
    if (!internal.lazy_poster) return;
    // "Set the video element's poster lazy load resumption steps to null."
    internal.lazy_poster = false;
    const data = dom.element_data.of(instance) orelse return;
    const attribute = data.findAttribute(null, "poster") orelse return;
    fetchPoster(instance, internal, attribute.value);
}

/// The video element's attribute change steps for its poster (any other HTML
/// element's poster attribute means nothing).
fn posterChangeSteps(instance: *runtime.Instance, _: []const u8, _: ?[]const u8, value: ?[]const u8, namespace: ?[]const u8) void {
    if (namespace != null) return;
    const data = dom.element_data.of(instance) orelse return;
    if (!std.mem.eql(u8, data.localName(), "video")) return;
    determinePosterFrame(instance, value);
}

/// HTML 4.8.9: "when the element is created or when the poster attribute is
/// set, changed, or removed, the user agent must run the following steps to
/// determine the element's poster frame (regardless of the value of the
/// element's show poster flag)" - the parser's attributes too, whose change
/// steps run as the element is created (dom.element_attributes.setParsed).
/// A renderer would show the frame; without one the fetch is still made, as
/// all three browsers make it (resource-timing/initiator-type/video.html's
/// "<video poster>": Chrome 157, Firefox 160 and Safari 27.2 pass).
fn determinePosterFrame(instance: *runtime.Instance, poster: ?[]const u8) void {
    // 1. "If there is an existing instance of this algorithm running for this
    //    video element, abort that instance of this algorithm without
    //    changing the poster frame" - its fetch, or its waiting resumption.
    const existing = Registry.get(instance);
    if (existing) |internal| {
        if (internal.poster) |loader| loader.cancel();
        internal.lazy_poster = false;
    }
    // 2. "If the poster attribute's value is the empty string or if the
    //    attribute is absent: set element's poster lazy load resumption
    //    steps to null. There is no poster frame; return."
    const value = poster orelse return;
    if (value.len == 0) return;
    const internal = existing orelse blk: {
        const made = Registry.createIn(instance, runtime.arenaOf(instance)) catch return;
        made.* = .{};
        break :blk made;
    };
    // 6. "If the will lazy load element steps given element return true:
    //    let posterResumptionSteps be the rest of this algorithm starting with
    //    the step labeled Fetch; set element's poster lazy load resumption
    //    steps to posterResumptionSteps; return." The browser that ships lazy
    //    media (Chrome: HTMLVideoElement's poster waits while the element is
    //    deferred, OnLazyLoadResumed) starts intersection-observing the
    //    element for it.
    if (dom.lazy_load_observer.willLazyLoad(instance)) {
        internal.lazy_poster = true;
        observePoster(instance);
        return;
    }
    fetchPoster(instance, internal, value);
}

/// "Determine the poster frame" from step 3 (the URL; step 6, lazy loading,
/// is the caller's), through the fetch.
fn fetchPoster(instance: *runtime.Instance, internal: *InternalState, value: []const u8) void {
    if (internal.poster == null) internal.poster = images.Loader.create(instance) catch return;
    // 3-4. Encoding-parse the value relative to the node document; failure is
    //    no poster frame (the loader starts nothing). 5. "A new request whose
    //    URL is url, client is the element's node document's relevant settings
    //    object, destination is "image", initiator type is "video",
    //    credentials mode is "include", and whose use-URL-credentials flag is
    //    set." 7. Fetch it, delaying the node document's load event. 8. An
    //    image obtained is the poster frame; otherwise there is none - and no
    //    event fires either way.
    internal.poster.?.start(value, .{ .initiator = .video, .fire_events = false }) catch {};
}

fn discardRealm(realm: runtime.Context) void {
    var iterator = Registry.iterator(realm.browserScope() orelse return) orelse return;
    while (iterator.next()) |entry| if (entry.internal.poster) |loader| {
        if (loader.realm == realm) loader.cancel();
    };
}

fn prepareAbort(document: *runtime.Instance) bool {
    var iterator = Registry.iterator(runtime.BrowserScope.ofInstance(document)) orelse return false;
    var marked = false;
    while (iterator.next()) |entry| if (entry.internal.poster) |loader| {
        marked = loader.markAbort(document) or marked;
    };
    return marked;
}

fn abortDocument(document: *runtime.Instance) void {
    var iterator = Registry.iterator(runtime.BrowserScope.ofInstance(document)) orelse return;
    while (iterator.next()) |entry| if (entry.internal.poster) |loader| loader.abortMarked(document);
}

/// Initialize instance (creates the instance)
/// Chains to parent class: HTMLElement -> Element -> Node -> EventTarget
pub fn init(
    allocator: std.mem.Allocator,
    comptime StateType: type,
    vtable: *const runtime.VTable,
    ctx: runtime.Context,
) !*runtime.Instance {
    // Chain through HTMLMediaElement so its load state is initialized.
    const instance = try interfaces.HTMLMediaElement.initWithState(allocator, StateType, vtable, ctx);
    // HTMLVideoElement has no additional initialization
    return instance;
}

/// Deinitialize instance
pub fn deinit(instance: *runtime.Instance) void {
    // The poster frame's fetch, if it had one.
    if (Registry.get(instance)) |internal| internal.deinit();
    Registry.remove(instance);
    // Chain to parent class
    interfaces.HTMLMediaElement.deinit(instance);
}

/// Constructor implementation
/// This is called when the interface is constructed from JavaScript
pub fn call_constructor(instance: *runtime.Instance) !void {
    _ = instance;
    // TODO: Implement constructor logic with parameters
}

/// The videoWidth getter steps (HTML 4.8.8):
/// 1. If this's readyState attribute is HAVE_NOTHING, then return 0.
/// 2. Return the natural width of the video in CSS pixels.
pub fn get_videoWidth(instance: *runtime.Instance) anyerror!u32 {
    if (try interfaces.HTMLMediaElement.get_readyState(instance) == interfaces.HTMLMediaElement.get_HAVE_NOTHING()) return 0;
    return dom.media_elements.videoSize(instance).width;
}

/// The videoHeight getter steps (HTML 4.8.8):
/// 1. If this's readyState attribute is HAVE_NOTHING, then return 0.
/// 2. Return the natural height of the video in CSS pixels.
pub fn get_videoHeight(instance: *runtime.Instance) anyerror!u32 {
    if (try interfaces.HTMLMediaElement.get_readyState(instance) == interfaces.HTMLMediaElement.get_HAVE_NOTHING()) return 0;
    return dom.media_elements.videoSize(instance).height;
}

/// Getter for disablePictureInPicture
pub fn get_disablePictureInPicture(instance: *runtime.Instance) anyerror!bool {
    _ = instance;
    return error.NotImplemented;
}

/// Setter for disablePictureInPicture
pub fn set_disablePictureInPicture(instance: *runtime.Instance, value: bool) anyerror!void {
    _ = instance;
    _ = value;
    return error.NotImplemented;
}

/// Operation: cancelVideoFrameCallback
pub fn call_cancelVideoFrameCallback(instance: *runtime.Instance, handle: u32) anyerror!void {
    _ = instance;
    _ = handle;
    return error.NotImplemented;
}

/// Operation: requestPictureInPicture
pub fn call_requestPictureInPicture(instance: *runtime.Instance) anyerror!runtime.JSValue {
    _ = instance;
    return error.NotImplemented;
}

/// Operation: requestVideoFrameCallback
pub fn call_requestVideoFrameCallback(instance: *runtime.Instance, callback: callbacks.VideoFrameRequestCallback) anyerror!u32 {
    _ = instance;
    _ = callback;
    return error.NotImplemented;
}

/// Media Playback Quality, getVideoPlaybackQuality(): a snapshot of this
/// element's frame counts, made anew on every call.
/// Spec: https://w3c.github.io/media-playback-quality/#dom-htmlvideoelement-getvideoplaybackquality
pub fn call_getVideoPlaybackQuality(instance: *runtime.Instance) anyerror!*runtime.Instance {
    // Step 1: "Let playbackQuality be a new instance of VideoPlaybackQuality."
    // It is made below with every value steps 2-5 set.

    // Step 2: "Set playbackQuality.creationTime to the current high
    // resolution time" - performance.now() of the relevant global, as
    // Chromium's VideoPlaybackQuality constructor reads
    // DOMWindowPerformance::performance(window)->now()
    // (third_party/blink/renderer/modules/mediasource/video_playback_quality.cc).
    // A realm with no Performance (a native test's) has no time origin: 0.
    const creation_time = dom.performance_timeline.now(instance.ctx) orelse 0;

    // Steps 3-5: the element's total, dropped and [DEPRECATED] corrupted
    // video frame counts. Each is 0 when the element is created and reset to
    // 0 by the media element load algorithm, and grows only as a decoder
    // displays, drops or finds corrupted frames. Chromium reads them from the
    // element's player (HTMLVideoElementMediaSource::getVideoPlaybackQuality:
    // WebMediaPlayer DecodedFrameCount, DroppedFrameCount and
    // CorruptedFrameCount, and 0, 0, 0 with no player); a new resource gets
    // a new player, which is the load algorithm's reset.
    // TODO(media_decoding, docs/platform-protocol.md 6.10.5): the protocol's
    // decoder has no frame-count read yet, and no decoder a Crane platform
    // compiles in decodes video (kit/media_decoding is WAV linear PCM), so no
    // video frame is ever decoded, displayed, dropped or found corrupted:
    // every count is 0. A video decoder adds that read and these steps ask
    // the element's decoder for it.
    const counts: struct { total: u32, dropped: u32, corrupted: u32 } = .{ .total = 0, .dropped = 0, .corrupted = 0 };

    // Step 6: "Return playbackQuality."
    return interfaces.VideoPlaybackQuality.initWith(runtime.allocatorOf(instance), instance.ctx, .{
        .playback_quality = .{
            .creation_time = creation_time,
            .total_video_frames = counts.total,
            .dropped_video_frames = counts.dropped,
            .corrupted_video_frames = counts.corrupted,
        },
    });
}
