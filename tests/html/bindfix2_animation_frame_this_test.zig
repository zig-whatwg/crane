//! An animation frame callback is invoked with no callback this value (lane
//! bindfix2, [ruling bindfix2-1]).
//!
//! HTML "run the animation frame callbacks" step 3.3: "Invoke callback with
//! « now » and "report"" - no callback this value, so WebIDL "invoke a
//! callback function" step 2 makes thisArg undefined. A strict function sees
//! undefined; a sloppy one sees the global object (OrdinaryCallBindThis). All
//! three browsers pass undefined: Blink's V8FrameCallback::Invoke calls
//! callback_->InvokeAndReportException(nullptr, highResTime)
//! (third_party/blink/renderer/core/dom/frame_request_callback_collection.cc,
//! chromium main dd1400e7357); WebKit's RequestAnimationFrameCallback.idl
//! declares no [CallbackThisValue] (Source/WebCore/dom/, main 2026-11-29), so
//! its generated invoke passes jsUndefined(); Gecko's nsRefreshDriver.cpp calls
//! mCallback->Call(timeStamp), whose generated overload passes undefined.
//! BSD/LGPL/MPL sources read, nothing copied.
//!
//! Crane passed the WindowProxy (src/browser/Context.zig invokeReporting, the
//! timers' helper), while its worker frames already passed undefined.

const std = @import("std");
const testing = std.testing;
const helper = @import("edges_node_holders_helpers.zig");

fn strictAndSloppy() !void {
    const page = try helper.Page.open();
    defer page.close();
    try page.run(
        \\globalThis.seen = [];
        \\requestAnimationFrame(function () { 'use strict'; seen.push(this === undefined ? 'undefined' : String(this)); });
        \\requestAnimationFrame(function () { seen.push(this === globalThis ? 'global' : String(this)); });
    );
    try page.settle();
    const got = try page.evaluate("seen.join(',')");
    defer testing.allocator.free(got);
    try testing.expectEqualStrings("undefined,global", got);
}

test "an animation frame callback's this is undefined: a strict one sees undefined, a sloppy one the global" {
    try helper.onFreshThread(strictAndSloppy);
}
