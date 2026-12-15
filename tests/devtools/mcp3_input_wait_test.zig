//! Lane mcp3 batch B, audit M7 (main's ruling (a), 2026-11-27 7:59 PM ET):
//! element input waits as Puppeteer's locator does. chrome-devtools-mcp's
//! click and fill act through `handle.asLocator()` (puppeteer-core 25.17.0
//! api/locators/locators.ts): the locator waits for a native form control to
//! lose its `disabled` attribute, and any failure of the action (a read-only
//! field, an element that cannot be filled) is tried again every 100 ms
//! (RETRY_DELAY) until the page's default timeout - DEFAULT_TIMEOUT, 5 s, times
//! the CPU throttling rate (McpPage.updateTimeouts) - ends it with a
//! TimeoutError, which handleActionError words as "The element did not become
//! interactive within the configured timeout." An element with no box
//! (display: none) is waited for the same way (main's ruling, 9:27 PM ET).
//!
//! Lane count1 ([ruling count1-6] (1)): the locator's timeout is measured on
//! a clock the test moves (mcp_test_clock.zig, through server.Options.clock).
//! Standing still, it never lets the timeout pass, so an element the page
//! enables later than the timeout - ten seconds, on the page's own timer - is
//! still acted on; moved past the timeout just after the locator starts, it
//! ends the wait at the next retry, so "acted on at once" is "acted on before
//! any retry", and "timed out" is the timeout text at exactly the timeout.
//! Real time is left one job: a lower bound the product must honour
//! (give_up.Elapsed - a page timer never fires early).

const std = @import("std");
const testing = std.testing;
const give_up = @import("give_up");
const Harness = @import("mcp1_harness.zig").Harness;
const TestClock = @import("mcp_test_clock.zig").TestClock;

/// When the page makes a late element usable: past the locator's timeout
/// (5 s, and 10 ms a character for a fill), so that only a timeout measured
/// on the test's clock - which does not move - waits for it.
const late_ms = 10_000;

fn navigate(h: *Harness, a: std.mem.Allocator, url: []const u8) !void {
    const r = try h.tool("navigate_page", try std.fmt.allocPrint(a, "{{\"pageId\":1,\"url\":{f}}}", .{std.json.fmt(url, .{})}));
    try testing.expect(!r.is_error);
}

fn uidOf(text: []const u8, needle: []const u8) ![]const u8 {
    var lines = std.mem.splitScalar(u8, text, '\n');
    while (lines.next()) |line| {
        if (std.mem.indexOf(u8, line, needle) == null) continue;
        const at = std.mem.indexOf(u8, line, "uid=") orelse return error.NoUid;
        const rest = line[at + "uid=".len ..];
        return rest[0 .. std.mem.indexOfScalar(u8, rest, ' ') orelse rest.len];
    }
    std.debug.print("no line with {s} in:\n{s}\n", .{ needle, text });
    return error.NoLine;
}

fn expectResult(text: []const u8, json: []const u8) !void {
    var buffer: [1024]u8 = undefined;
    const want = try std.fmt.bufPrint(&buffer, "Script ran on page and returned:\n```json\n{s}\n```", .{json});
    try testing.expectEqualStrings(want, text);
}

fn timeoutText(a: std.mem.Allocator, uid: []const u8) ![]const u8 {
    return std.fmt.allocPrint(a, "Error: Failed to interact with the element with uid {s}. The element did not become interactive within the configured timeout.", .{uid});
}

const Answer = struct { text: []const u8, is_error: bool };

/// A tools/call's text, and whether it is an error.
fn callTool(h: *Harness, name: []const u8, arguments: []const u8) !Answer {
    const r = try h.tool(name, arguments);
    return .{ .text = r.text, .is_error = r.is_error };
}

/// A tools/call whose locator the clock passes `timeout_ms` on just after it
/// starts (the locator's start is the clock's first read in the call): it
/// ends at its first retry, if it makes one.
fn pastTimeout(h: *Harness, clock: *TestClock, timeout_ms: u64, name: []const u8, arguments: []const u8) !Answer {
    clock.jumpAfterNextRead(timeout_ms);
    defer clock.disarm();
    return callTool(h, name, arguments);
}

/// The locator's timeout for a click (DEFAULT_TIMEOUT, no throttling).
const click_timeout_ms = 5_000;

/// The locator's timeout for a fill of `value` (fillFormElements' 10 ms a
/// character more).
fn fillTimeoutMs(value: []const u8) u64 {
    return 5_000 + 10 * value.len;
}

test "click waits as Puppeteer's locator does: a disabled or unrendered element is clicked once it can be, the timeout text if it never can" {
    var clock: TestClock = .{};
    var h: Harness = .{};
    h.options.clock = clock.tickClock();
    try h.start();
    defer h.stop();
    const a = h.arena.allocator();

    try navigate(&h, a,
        \\data:text/html,<!doctype html><title>Disabled</title>
        \\<button id=late disabled>Late</button>
        \\<button id=never disabled>Never</button>
        \\<fieldset disabled><button id=fs>Fieldset</button></fieldset>
        \\<select id=sel aria-label=Pick><option value=a>Alpha</option><option value=b disabled>Beta</option></select>
        \\<button id=shown>Shown</button>
        \\<button id=gone>Gone</button>
        \\<script>
        \\window.clicks = [];
        \\document.addEventListener('click', e => clicks.push(e.target.id + ':' + e.isTrusted), true);
        \\</script>
    );
    // Verbose: a combobox's options are listed.
    var r = try h.tool("take_snapshot", "{\"pageId\":1,\"verbose\":true}");
    try testing.expect(!r.is_error);
    const snap = try a.dupe(u8, r.text);
    const late = try a.dupe(u8, try uidOf(snap, "button \"Late\""));
    const never = try a.dupe(u8, try uidOf(snap, "button \"Never\""));
    const fs = try a.dupe(u8, try uidOf(snap, "button \"Fieldset\""));
    const beta = try a.dupe(u8, try uidOf(snap, "option \"Beta\""));
    const shown = try a.dupe(u8, try uidOf(snap, "button \"Shown\""));
    const gone = try a.dupe(u8, try uidOf(snap, "button \"Gone\""));

    // Enabled ten seconds from now, past the locator's 5 s timeout - which
    // the clock, standing still, never reaches: the click waits for it, then
    // clicks (a disabled button would swallow the click: "late:true" is the
    // click after it was enabled).
    r = try h.tool("evaluate_script", try std.fmt.allocPrint(a, "{{\"pageId\":1,\"function\":\"() => {{ setTimeout(() => {{ document.getElementById('late').disabled = false; document.querySelector('option[value=b]').disabled = false; }}, {d}); }}\"}}", .{late_ms}));
    try testing.expect(!r.is_error);
    var t = try callTool(&h, "click", try std.fmt.allocPrint(a, "{{\"pageId\":1,\"uid\":\"{s}\"}}", .{late}));
    try testing.expectEqualStrings("Successfully clicked on the element", t.text);
    r = try h.tool("evaluate_script", "{\"pageId\":1,\"function\":\"() => clicks.join(',')\"}");
    try expectResult(r.text, "\"late:true\"");

    // A native option (selectNativeSelectOption falls back to the locator for a disabled one): selected once enabled.
    t = try callTool(&h, "click", try std.fmt.allocPrint(a, "{{\"pageId\":1,\"uid\":\"{s}\"}}", .{beta}));
    try testing.expectEqualStrings("Successfully clicked on the element", t.text);
    r = try h.tool("evaluate_script", "{\"pageId\":1,\"function\":\"() => document.getElementById('sel').value\"}");
    try expectResult(r.text, "\"b\"");

    // display: none after the snapshot, shown again a second later: clicked
    // once it has a box - no sooner than the page's 1 s timer (a lower bound;
    // 100 ms off it for the rounding of two clocks).
    const shown_since = give_up.Elapsed.start();
    r = try h.tool("evaluate_script", "{\"pageId\":1,\"function\":\"() => { const s = document.getElementById('shown'); s.style.display = 'none'; document.getElementById('gone').style.display = 'none'; setTimeout(() => { s.style.display = ''; }, 1000); }\"}");
    try testing.expect(!r.is_error);
    t = try callTool(&h, "click", try std.fmt.allocPrint(a, "{{\"pageId\":1,\"uid\":\"{s}\"}}", .{shown}));
    try testing.expectEqualStrings("Successfully clicked on the element", t.text);
    try shown_since.expectAtLeast(900, "the click waited for the button's box");
    r = try h.tool("evaluate_script", "{\"pageId\":1,\"function\":\"() => clicks.join(',')\"}");
    try expectResult(r.text, "\"late:true,shown:true\"");

    // Never shown: the timeout text, not a refusal - once the clock is at
    // the timeout.
    t = try pastTimeout(&h, &clock, click_timeout_ms, "click", try std.fmt.allocPrint(a, "{{\"pageId\":1,\"uid\":\"{s}\"}}", .{gone}));
    try testing.expect(t.is_error);
    try testing.expectEqualStrings(try timeoutText(a, gone), t.text);

    // Never enabled: Puppeteer's TimeoutError at DEFAULT_TIMEOUT (5 s at no
    // throttling) on the clock.
    t = try pastTimeout(&h, &clock, click_timeout_ms, "click", try std.fmt.allocPrint(a, "{{\"pageId\":1,\"uid\":\"{s}\"}}", .{never}));
    try testing.expect(t.is_error);
    try testing.expectEqualStrings(try timeoutText(a, never), t.text);

    // Disabled by its fieldset: Puppeteer's condition reads the control's own
    // attribute, so the click is sent at once - before any retry, which the
    // clock, past the timeout once the locator started, would have ended in
    // the timeout text - and HTML's disabled form control swallows it (no
    // click event).
    t = try pastTimeout(&h, &clock, click_timeout_ms, "click", try std.fmt.allocPrint(a, "{{\"pageId\":1,\"uid\":\"{s}\"}}", .{fs}));
    try testing.expectEqualStrings("Successfully clicked on the element", t.text);
    r = try h.tool("evaluate_script", "{\"pageId\":1,\"function\":\"() => clicks.join(',')\"}");
    try expectResult(r.text, "\"late:true,shown:true\"");
}

test "fill waits as Puppeteer's locator does: a read-only field is filled once writable; what cannot be filled ends in the timeout text" {
    var clock: TestClock = .{};
    var h: Harness = .{};
    h.options.clock = clock.tickClock();
    try h.start();
    defer h.stop();
    const a = h.arena.allocator();

    try navigate(&h, a,
        \\data:text/html,<!doctype html><title>Read-only</title>
        \\<input id=late readonly value=fixed aria-label=Late>
        \\<input id=never readonly value=fixed aria-label=Never>
        \\<input id=hidden aria-label=Hidden>
        \\<input id=btn type=button value=Label>
        \\<button id=plain>Plain</button>
    );
    var r = try h.tool("take_snapshot", "{\"pageId\":1}");
    try testing.expect(!r.is_error);
    const snap = try a.dupe(u8, r.text);
    const late = try a.dupe(u8, try uidOf(snap, "textbox \"Late\""));
    const never = try a.dupe(u8, try uidOf(snap, "textbox \"Never\""));
    const hidden = try a.dupe(u8, try uidOf(snap, "textbox \"Hidden\""));
    const btn = try a.dupe(u8, try uidOf(snap, "button \"Label\""));
    const plain = try a.dupe(u8, try uidOf(snap, "button \"Plain\""));

    // The hidden field shown a second from now, the read-only one writable
    // ten seconds from now - past the locator's timeout, which the clock,
    // standing still, never reaches: each fill is tried again until it can be
    // made. The hidden one no sooner than the page's 1 s timer (a lower
    // bound; 100 ms off it for the rounding of two clocks); the read-only
    // one's value shows it was filled once writable.
    const hidden_since = give_up.Elapsed.start();
    r = try h.tool("evaluate_script", try std.fmt.allocPrint(a, "{{\"pageId\":1,\"function\":\"() => {{ const h = document.getElementById('hidden'); h.style.display = 'none'; setTimeout(() => {{ h.style.display = ''; }}, 1000); setTimeout(() => {{ document.getElementById('late').readOnly = false; }}, {d}); }}\"}}", .{late_ms}));
    try testing.expect(!r.is_error);
    var t = try callTool(&h, "fill", try std.fmt.allocPrint(a, "{{\"pageId\":1,\"uid\":\"{s}\",\"value\":\"seen\"}}", .{hidden}));
    try testing.expectEqualStrings("Successfully filled out the element", t.text);
    try hidden_since.expectAtLeast(900, "the fill waited for the field's box");
    t = try callTool(&h, "fill", try std.fmt.allocPrint(a, "{{\"pageId\":1,\"uid\":\"{s}\",\"value\":\"changed\"}}", .{late}));
    try testing.expectEqualStrings("Successfully filled out the element", t.text);

    // Never writable: the timeout text at DEFAULT_TIMEOUT + 10 ms a character
    // (fillFormElements) on the clock.
    t = try pastTimeout(&h, &clock, fillTimeoutMs("changed"), "fill", try std.fmt.allocPrint(a, "{{\"pageId\":1,\"uid\":\"{s}\",\"value\":\"changed\"}}", .{never}));
    try testing.expect(t.is_error);
    try testing.expectEqualStrings(try timeoutText(a, never), t.text);

    // An <input type=button> is an 'other-input' to Puppeteer: its value is
    // set directly - at once, before any retry, which the clock, past the
    // timeout once the locator started, would have ended in the timeout text.
    t = try pastTimeout(&h, &clock, fillTimeoutMs("Pressed"), "fill", try std.fmt.allocPrint(a, "{{\"pageId\":1,\"uid\":\"{s}\",\"value\":\"Pressed\"}}", .{btn}));
    try testing.expectEqualStrings("Successfully filled out the element", t.text);

    // A <button> cannot be filled ('unknown'): tried until the timeout, then its text.
    t = try pastTimeout(&h, &clock, fillTimeoutMs("x"), "fill", try std.fmt.allocPrint(a, "{{\"pageId\":1,\"uid\":\"{s}\",\"value\":\"x\"}}", .{plain}));
    try testing.expect(t.is_error);
    try testing.expectEqualStrings(try timeoutText(a, plain), t.text);

    r = try h.tool("evaluate_script", "{\"pageId\":1,\"function\":\"() => [document.getElementById('late').value, document.getElementById('never').value, document.getElementById('btn').value, document.getElementById('hidden').value]\"}");
    try expectResult(r.text, "[\"changed\",\"fixed\",\"Pressed\",\"seen\"]");
}
