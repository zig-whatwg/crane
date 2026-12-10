//! Implementation for VideoPlaybackQuality interface
//!
//! Media Playback Quality: a snapshot of an HTMLVideoElement's frame counts,
//! made by getVideoPlaybackQuality() (steps 1-6 set every attribute when the
//! object is made; none changes after).
//! Spec: https://w3c.github.io/media-playback-quality/#videoplaybackquality-interface
//!
//! corruptedVideoFrames is deprecated ("may or may not be present in current
//! implementations"). Golden rule 2, no newer spec involved, the browsers
//! split 2-1: Chrome ships it (chromium/chromium 1509ea574,
//! third_party/blink/renderer/modules/mediasource/video_playback_quality.idl,
//! `[Measure] readonly attribute unsigned long corruptedVideoFrames`), Safari
//! ships it (WebKit 22d3cbb95,
//! Source/WebCore/Modules/mediasource/VideoPlaybackQuality.idl, "Deprecated!")
//! and Firefox does not (mozilla-firefox/firefox 931381b11,
//! dom/webidl/VideoPlaybackQuality.webidl). wpt.fyi stable runs of
//! 2026-12-09 at WPT 4b24294e92, media-playback-quality/idlharness.window.html:
//! Chrome 159 30/30, Safari 27.2 30/30, Firefox 162 28/30 (its two failures
//! are corruptedVideoFrames). The majority and the spec text both keep it, so
//! Crane exposes it.

const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const typedefs = @import("typedefs");
const VideoPlaybackQuality = interfaces.VideoPlaybackQuality;

pub const State = VideoPlaybackQuality.State;

pub const ImplError = error{
    InvalidStateError,
};

/// What getVideoPlaybackQuality() steps 2-5 set.
pub const InternalState = struct {
    /// Step 2: the current high resolution time when the object was made.
    creation_time: typedefs.DOMHighResTimeStamp,
    /// Step 3: the element's total video frame count.
    total_video_frames: u32,
    /// Step 4: the element's dropped video frame count.
    dropped_video_frames: u32,
    /// Step 5 [DEPRECATED]: the element's corrupted video frame count.
    corrupted_video_frames: u32,
};

/// `interfaces.VideoPlaybackQuality.initWith(.., .{ .playback_quality = ... })`:
/// getVideoPlaybackQuality() makes the object with every value it reads.
pub const construction_args = .{"playback_quality"};

pub fn initOwn(instance: *runtime.Instance, allocator: std.mem.Allocator, comptime StateType: type, args: anytype) !void {
    _ = allocator;
    _ = StateType;
    const internal = try runtime.arenaOf(instance).create(InternalState);
    internal.* = if (@hasField(@TypeOf(args), "playback_quality")) .{
        .creation_time = args.playback_quality.creation_time,
        .total_video_frames = args.playback_quality.total_video_frames,
        .dropped_video_frames = args.playback_quality.dropped_video_frames,
        .corrupted_video_frames = args.playback_quality.corrupted_video_frames,
    } else .{
        .creation_time = 0,
        .total_video_frames = 0,
        .dropped_video_frames = 0,
        .corrupted_video_frames = 0,
    };
    instance.getState(State).own._internal = internal;
}

pub fn deinitOwn(instance: *runtime.Instance) void {
    const state = instance.getState(State);
    const internal = state.own._internal orelse return;
    state.own._internal = null;
    runtime.arenaOf(instance).destroy(InternalState, internal);
}

fn internalOf(instance: *runtime.Instance) !*const InternalState {
    const state = instance.stateAs(State) orelse return error.InvalidStateError;
    return state.own._internal orelse error.InvalidStateError;
}

/// "The creationTime attribute MUST return the current high resolution time
/// for when object was created."
pub fn get_creationTime(instance: *runtime.Instance) anyerror!typedefs.DOMHighResTimeStamp {
    return (try internalOf(instance)).creation_time;
}

/// "The droppedVideoFrames attribute MUST return the total number of frames
/// dropped predecode or dropped because the frame missed its display
/// deadline."
pub fn get_droppedVideoFrames(instance: *runtime.Instance) anyerror!u32 {
    return (try internalOf(instance)).dropped_video_frames;
}

/// "The totalVideoFrames attribute MUST return the total number of frames
/// that would have been displayed if no frames are dropped."
pub fn get_totalVideoFrames(instance: *runtime.Instance) anyerror!u32 {
    return (try internalOf(instance)).total_video_frames;
}

/// "[DEPRECATED] The corruptedVideoFrames attribute MUST return the total
/// number of corrupted frames that have been detected." Exposed by golden
/// rule 2 (the file's header).
pub fn get_corruptedVideoFrames(instance: *runtime.Instance) anyerror!u32 {
    return (try internalOf(instance)).corrupted_video_frames;
}
