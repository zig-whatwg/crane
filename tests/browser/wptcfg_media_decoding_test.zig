//! A Browser plays WAV through its platform's media decoding (lane wptcfg,
//! D4: the user, 2026-11-09 - "our default platform for running wpt should
//! get its own implementation of these things ... The platform itself that
//! is compiled in will decide if these features are built within the
//! platform or dynamically link out"). Crane's default platforms - darwin,
//! linux and testing - compose the built-in WAV decoder (src/platform/kit/
//! media_decoding/) behind the media_decoding capability, and HTML's media
//! element reaches it through the protocol (mediaCanPlayType,
//! openMediaDecoder, pushMediaData), as a browser reaches its own decoders:
//! no host passes one in. There is no WebM decoder yet, so canPlayType
//! answers "" for WebM - as for every type the platform cannot play.
//!
//! The page is the local site's (site.zig, through site_host.zig): /a.html,
//! and /tone.wav - half a second of 8 kHz mono 8-bit PCM. These drove the
//! retired console until lane norepl1 (GitHub #549).
const std = @import("std");
const SiteHost = @import("site_host.zig").SiteHost;

test "canPlayType answers for WAV from the platform's decoder: maybe without codecs, probably for PCM" {
    var h = try SiteHost.start();
    defer h.stop();
    try h.open("/a.html");
    try h.expectString("document.createElement('audio').canPlayType('audio/wav')", "maybe");
    try h.expectString("document.createElement('video').canPlayType('audio/wav; codecs=\"1\"')", "probably");
}

test "a WAV loads its metadata: loadedmetadata, with the duration its header gives" {
    var h = try SiteHost.start();
    defer h.stop();
    try h.open("/a.html");
    try h.expectString(
        "new Promise((resolve) => { const a = document.createElement('audio'); " ++
            "a.onloadedmetadata = () => resolve('loadedmetadata ' + a.duration); " ++
            "a.onerror = () => resolve('error ' + a.error.code); a.src = '/tone.wav'; })",
        "loadedmetadata 0.5",
    );
}

test "a WAV plays to its end: play() resolves, then ended, paused at its duration" {
    var h = try SiteHost.start();
    defer h.stop();
    try h.open("/a.html");
    try h.expectString(
        "new Promise((resolve) => { const a = document.createElement('audio'); let log = ''; " ++
            "a.onended = () => resolve(log + 'ended ' + a.ended + ' paused ' + a.paused + ' at ' + a.currentTime); " ++
            "a.onerror = () => resolve('error ' + a.error.code); a.src = '/tone.wav'; " ++
            "a.play().then(() => { log += 'played; '; }, (e) => resolve('play rejected: ' + e.name)); })",
        "played; ended true paused true at 0.5",
    );
}

test "no WebM, Ogg or MP4 decoder is built in: canPlayType answers \"\"" {
    var h = try SiteHost.start();
    defer h.stop();
    try h.open("/a.html");
    try h.expectString(
        "['video/webm', 'audio/webm', 'video/webm; codecs=\"vp9, opus\"', 'audio/webm; codecs=vorbis', 'audio/ogg', 'video/mp4', 'audio/mpeg']" ++
            ".map((type) => document.createElement('video').canPlayType(type)).join('|')",
        "||||||",
    );
}
