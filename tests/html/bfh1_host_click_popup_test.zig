//! A link the user activates opens its popup (lane bfh1, [ruling bfh1-2]):
//! the click is the host's input - the WPT runner's WebDriver remote end, a
//! CDP Input.dispatchMouseEvent - so no script runs as the link's activation
//! behaviour follows the hyperlink, and "the rules for choosing a navigable"
//! step 8 makes the new top-level traversable with no entry realm. Its
//! creator is the link's own browsing context's active document (HTML
//! "create a new auxiliary browsing context and document" step 4), not the
//! entry realm, which is none: until every Window realm was entered per
//! call, the Browser's first page stayed entered for its life and stood in
//! for it - and a link in any other page (a host tab, a popup) opened
//! nothing when the user clicked it.
//!
//! The input comes the way a user's does, through html.user_input.

const std = @import("std");
const testing = std.testing;
const html = @import("html");
const dom = @import("dom");
const runtime = @import("runtime");
const browser_mod = @import("browser");
const helpers = @import("edges_node_holders_helpers.zig");

const user_input = html.user_input;

fn documentOf(page: helpers.Page) !*runtime.Instance {
    const context = page.browser.current_context orelse return error.NoPage;
    return context.document_instance orelse error.NoDocument;
}

fn element(document: *runtime.Instance, selector: []const u8) !*runtime.Instance {
    return (try dom.selector_matching.querySelector(document, selector)) orelse error.NoElement;
}

/// A click on `target`: the pointer moves there, presses and releases.
fn click(target: *runtime.Instance) void {
    var pointer = user_input.Pointer{};
    user_input.pointerMove(&pointer, target, .{});
    pointer.click_count = 1;
    user_input.pointerDown(&pointer, 0, .{});
    user_input.pointerUp(&pointer, 0, .{});
}

/// How many top-level traversables the Browser has open: its page and its
/// popups.
fn traversableCount(browser: *browser_mod.Browser) !usize {
    const list = try browser.traversables(testing.allocator);
    defer browser_mod.Browser.freeTraversables(testing.allocator, list);
    return list.len;
}

fn userClickOnATargetedLink(target_attribute: []const u8) !void {
    const page = try helpers.Page.open();
    defer page.close();
    const setup = try std.fmt.allocPrint(testing.allocator, "document.body.innerHTML = '<a id=link target={s} href=\"about:blank#opened\">open</a>';", .{target_attribute});
    defer testing.allocator.free(setup);
    try page.run(setup);
    try page.settle();
    const before = try traversableCount(page.browser);

    click(try element(try documentOf(page), "#link"));
    try page.settle();

    // The popup the link's target named is open.
    try testing.expectEqual(before + 1, try traversableCount(page.browser));
}

fn userClickOnBlankLink() !void {
    try userClickOnATargetedLink("_blank");
}

fn userClickOnNamedLink() !void {
    try userClickOnATargetedLink("bfh1-named");
}

test "a user's click on a target=_blank link opens its popup with no script running" {
    try helpers.onFreshThread(userClickOnBlankLink);
}

test "a user's click on a link targeting a new name opens its popup with no script running" {
    try helpers.onFreshThread(userClickOnNamedLink);
}
