//! A Window's Performance is on its Browser's `.event_timings` list
//! (dom.browser_object_lists) only while it has Event Timing work pending,
//! and leaves it on every path: the work is dispatched (a pointerdown still
//! waiting for its pointerup, its duration set, is no work until then), the
//! Window's document is navigated away while it has work, or the frame
//! whose Window has work is removed (lane
//! bindfix2 batch 2; the integrator's condition on the list, 2026-11-29).
//! The list holds a Performance by its address: one left behind after the
//! Performance's teardown would be read by the next rendering update. Each
//! test runs a Browser on std.testing.allocator, which reports any leak.

const std = @import("std");
const testing = std.testing;
const html = @import("html");
const dom = @import("dom");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const helpers = @import("edges_node_holders_helpers.zig");

const user_input = html.user_input;

fn documentOf(page: helpers.Page) !*runtime.Instance {
    const context = page.browser.current_context orelse return error.NoPage;
    return context.document_instance orelse error.NoDocument;
}

fn element(document: *runtime.Instance, selector: []const u8) !*runtime.Instance {
    return (try dom.selector_matching.querySelector(document, selector)) orelse error.NoElement;
}

/// How many Performance objects the Browser of `any` has listed.
fn listed(any: *runtime.Instance) usize {
    const list = dom.browser_object_lists.existing(any, .event_timings) orelse return 0;
    return list.slice().len;
}

fn collect(page: helpers.Page) !void {
    try page.settle();
    try page.run("collectNow();");
    try page.settle();
    try page.run("collectNow();");
    try page.settle();
}

fn dispatchedWorkLeaves() !void {
    const page = try helpers.Page.open();
    defer page.close();
    try page.run("document.body.innerHTML = '<div id=t>t</div>';");
    const document = try documentOf(page);
    const target = try element(document, "#t");
    var pointer = user_input.Pointer{};
    user_input.pointerMove(&pointer, target, .{});
    pointer.click_count = 1;
    user_input.pointerDown(&pointer, 0, .{});
    user_input.pointerUp(&pointer, 0, .{});
    try testing.expectEqual(@as(usize, 1), listed(document));
    // The rendering update dispatches the entries: nothing is pending.
    try page.settle();
    try testing.expectEqual(@as(usize, 0), listed(document));
}

test "a Window's Performance leaves the event_timings list once its entries are dispatched" {
    try helpers.onFreshThread(dispatchedWorkLeaves);
}

fn navigatedAwayLeaves() !void {
    const page = try helpers.Page.open();
    defer page.close();
    try page.run("document.body.innerHTML = '<div id=t>t</div>';");
    const document = try documentOf(page);
    const target = try element(document, "#t");
    var pointer = user_input.Pointer{};
    user_input.pointerMove(&pointer, target, .{});
    pointer.click_count = 1;
    // A pointerdown waiting for its pointerup, and its mousedown waiting for
    // the next rendering update: the Window has work pending.
    user_input.pointerDown(&pointer, 0, .{});
    try testing.expectEqual(@as(usize, 1), listed(document));
    // The document is navigated away before any rendering update.
    try page.browser.navigate("about:blank", .window);
    const next = page.browser.current_context orelse return error.NoPage;
    try next.loadHTML("<!doctype html><body>next</body>", .{ .base_url = "about:blank" });
    try next.runScript("globalThis.collectNow = () => { TestUtils.gc(); TestUtils.gc(); };");
    try collect(page);
    const next_document = try documentOf(page);
    try testing.expectEqual(@as(usize, 0), listed(next_document));
}

test "a Window navigated away with a pointerdown pending leaves no Performance on the event_timings list" {
    try helpers.onFreshThread(navigatedAwayLeaves);
}

fn removedFrameLeaves() !void {
    const page = try helpers.Page.open();
    defer page.close();
    try page.run("document.body.innerHTML = '<iframe srcdoc=\"<div id=f>f</div>\"></iframe>';");
    try page.settle();
    const document = try documentOf(page);
    const iframe = try element(document, "iframe");
    const frame_document = (try interfaces.HTMLIFrameElement.get_contentDocument(iframe)) orelse return error.NoFrameDocument;
    const target = try element(frame_document, "#f");
    var pointer = user_input.Pointer{};
    user_input.pointerMove(&pointer, target, .{});
    pointer.click_count = 1;
    user_input.pointerDown(&pointer, 0, .{});
    try testing.expectEqual(@as(usize, 1), listed(document));
    // The frame goes, its Window with it, before any rendering update.
    try page.run("document.querySelector('iframe').remove();");
    try collect(page);
    try testing.expectEqual(@as(usize, 0), listed(document));
}

test "a frame removed with a pointerdown pending in it leaves no Performance on the event_timings list" {
    try helpers.onFreshThread(removedFrameLeaves);
}
