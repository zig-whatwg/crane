//! WebDriver's input commands, run by the remote end (src/webdriver) on its
//! Browser's thread: Perform Actions and Release Actions (15.7-15.8), Element
//! Click (12.5.1) and Element Send Keys (12.5.3). The events are the
//! engine's (html.user_input); these pin what the remote end dispatches and
//! when it answers.
const std = @import("std");
const testing = std.testing;
const h = @import("harness.zig");

const page =
    \\<!doctype html><body>
    \\<input id=field>
    \\<button id=button>go</button>
    \\<select id=choice><option>a</option><option id=second>b</option></select>
    \\<input id=file type=file>
    \\<p id=plain>plain</p>
    \\<script>
    \\globalThis.seen = [];
    \\for (const type of ['keydown', 'keyup', 'click', 'change'])
    \\  document.addEventListener(type, e => seen.push(type + ':' + (e.key || e.target.id)), true);
    \\</script>
    \\</body>
;

fn reference(harness: *h.Harness, selector: []const u8) ![]u8 {
    var params: std.Io.Writer.Allocating = .init(testing.allocator);
    defer params.deinit();
    try params.writer.writeAll("{\"using\":\"css selector\",\"value\":");
    try std.json.Stringify.encodeJsonString(selector, .{}, &params.writer);
    try params.writer.writeByte('}');
    const answer = try harness.send(.find_element, params.written());
    defer answer.deinit();
    return h.referenceOf(try answer.data(), h.element_identifier);
}

fn seen(harness: *h.Harness) ![]u8 {
    const json = try harness.eval("const s = seen.join(' '); seen.length = 0; return s;");
    return json;
}

fn performsActions() !void {
    var harness = try h.Harness.start(page);
    defer harness.deinit();
    const field = try reference(&harness, "#field");
    defer testing.allocator.free(field);

    // A pointer source moves to the button and clicks it; a key source types
    // into the focused field.
    const button = try reference(&harness, "#button");
    defer testing.allocator.free(button);
    const click = try std.fmt.allocPrint(testing.allocator,
        \\{{"actions":[{{"type":"pointer","id":"mouse","actions":[{{"type":"pointerMove","origin":{{"{s}":"{s}"}},"x":0,"y":0}},{{"type":"pointerDown","button":0}},{{"type":"pointerUp","button":0}}]}}]}}
    , .{ h.element_identifier, button });
    defer testing.allocator.free(click);
    const clicked = try harness.send(.perform_actions, click);
    defer clicked.deinit();
    try testing.expectEqualStrings("null", try clicked.data());
    const after_click = try seen(&harness);
    defer testing.allocator.free(after_click);
    try testing.expectEqualStrings("\"click:button\"", after_click);

    try harness.browser.current_context.?.runScript("document.getElementById('field').focus();");
    const typed = try harness.send(.perform_actions,
        \\{"actions":[{"type":"key","id":"kb","actions":[{"type":"keyDown","value":"a"},{"type":"keyUp","value":"a"},{"type":"pause","duration":5},{"type":"keyDown","value":"b"},{"type":"keyUp","value":"b"}]}]}
    );
    defer typed.deinit();
    _ = try typed.data();
    const value = try harness.eval("return document.getElementById('field').value;");
    defer testing.allocator.free(value);
    try testing.expectEqualStrings("\"ab\"", value);
    const keys_seen = try seen(&harness);
    defer testing.allocator.free(keys_seen);
    try testing.expectEqualStrings("\"keydown:a keyup:a keydown:b keyup:b\"", keys_seen);

    // A malformed sequence: invalid argument; a wheel scroll: unsupported.
    const malformed = try harness.send(.perform_actions, "{\"actions\":[{\"type\":\"key\",\"id\":\"kb\",\"actions\":[{\"type\":\"keyDown\",\"value\":\"ab\"}]}]}");
    defer malformed.deinit();
    try testing.expectEqual(h.ErrorCode.invalid_argument, try malformed.errorCode());
    const not_a_list = try harness.send(.perform_actions, "{\"actions\":1}");
    defer not_a_list.deinit();
    try testing.expectEqual(h.ErrorCode.invalid_argument, try not_a_list.errorCode());

    // An element origin no command found: no such element, when dispatched.
    const unknown = try std.fmt.allocPrint(testing.allocator,
        \\{{"actions":[{{"type":"pointer","id":"mouse","actions":[{{"type":"pointerMove","origin":{{"{s}":"nope"}}}}]}}]}}
    , .{h.element_identifier});
    defer testing.allocator.free(unknown);
    const unknown_answer = try harness.send(.perform_actions, unknown);
    defer unknown_answer.deinit();
    try testing.expectEqual(h.ErrorCode.no_such_element, try unknown_answer.errorCode());
}

test "Perform Actions: pointer and key sources, ticks, and the errors of extraction and dispatch (15.7)" {
    try h.onFreshThread(performsActions);
}

fn releasesWhatIsHeld() !void {
    var harness = try h.Harness.start(page);
    defer harness.deinit();
    try harness.browser.current_context.?.runScript("document.getElementById('field').focus();");
    // Shift goes down and stays down.
    const held = try harness.send(.perform_actions, "{\"actions\":[{\"type\":\"key\",\"id\":\"kb\",\"actions\":[{\"type\":\"keyDown\",\"value\":\"\\uE008\"}]}]}");
    defer held.deinit();
    _ = try held.data();
    const down = try seen(&harness);
    defer testing.allocator.free(down);
    try testing.expectEqualStrings("\"keydown:Shift\"", down);
    // Release Actions dispatches the input cancel list: Shift's keyUp.
    const released = try harness.send(.release_actions, "{}");
    defer released.deinit();
    try testing.expectEqualStrings("null", try released.data());
    const up = try seen(&harness);
    defer testing.allocator.free(up);
    try testing.expectEqualStrings("\"keyup:Shift\"", up);
    // The input state was reset: nothing is held, nothing to release.
    const again = try harness.send(.release_actions, "{}");
    defer again.deinit();
    _ = try again.data();
    const nothing = try seen(&harness);
    defer testing.allocator.free(nothing);
    try testing.expectEqualStrings("\"\"", nothing);
}

test "Release Actions dispatches the input cancel list in reverse and resets the input state (15.8)" {
    try h.onFreshThread(releasesWhatIsHeld);
}

fn clicksAndTypes() !void {
    var harness = try h.Harness.start(page);
    defer harness.deinit();

    // Element Click on a button: a click at it.
    const button = try reference(&harness, "#button");
    defer testing.allocator.free(button);
    const clicked = try harness.sendTo(.element_click, button, "{}");
    defer clicked.deinit();
    try testing.expectEqualStrings("null", try clicked.data());
    const after = try seen(&harness);
    defer testing.allocator.free(after);
    try testing.expectEqualStrings("\"click:button\"", after);

    // On an option: its select is clicked, the option selected, change fired.
    const option = try reference(&harness, "#second");
    defer testing.allocator.free(option);
    const picked = try harness.sendTo(.element_click, option, "{}");
    defer picked.deinit();
    _ = try picked.data();
    const index = try harness.eval("return document.getElementById('choice').selectedIndex;");
    defer testing.allocator.free(index);
    try testing.expectEqualStrings("1", index);

    // On a file input: invalid argument.
    const file = try reference(&harness, "#file");
    defer testing.allocator.free(file);
    const file_click = try harness.sendTo(.element_click, file, "{}");
    defer file_click.deinit();
    try testing.expectEqual(h.ErrorCode.invalid_argument, try file_click.errorCode());

    // Element Send Keys: focus, then the characters.
    const field = try reference(&harness, "#field");
    defer testing.allocator.free(field);
    const sent = try harness.sendTo(.element_send_keys, field, "{\"text\":\"Hi!\"}");
    defer sent.deinit();
    _ = try sent.data();
    const value = try harness.eval("return [document.activeElement.id, document.getElementById('field').value];");
    defer testing.allocator.free(value);
    try testing.expectEqualStrings("[\"field\",\"Hi!\"]", value);

    // An element that takes no keyboard input: element not interactable;
    // no text: invalid argument.
    const plain = try reference(&harness, "#plain");
    defer testing.allocator.free(plain);
    const refused = try harness.sendTo(.element_send_keys, plain, "{\"text\":\"x\"}");
    defer refused.deinit();
    try testing.expectEqual(h.ErrorCode.element_not_interactable, try refused.errorCode());
    const no_text = try harness.sendTo(.element_send_keys, field, "{}");
    defer no_text.deinit();
    try testing.expectEqual(h.ErrorCode.invalid_argument, try no_text.errorCode());

    // A removed element: stale element reference.
    try harness.browser.current_context.?.runScript("document.getElementById('button').remove();");
    const stale = try harness.sendTo(.element_click, button, "{}");
    defer stale.deinit();
    try testing.expectEqual(h.ErrorCode.stale_element_reference, try stale.errorCode());
}

test "Element Click and Element Send Keys (12.5.1, 12.5.3)" {
    try h.onFreshThread(clicksAndTypes);
}

fn pressesAtTheViewportOrigin() !void {
    var harness = try h.Harness.start(page);
    defer harness.deinit();
    try harness.browser.current_context.?.runScript("document.addEventListener('pointerdown', e => seen.push('pointerdown:' + e.target.localName), true);");
    // A mouse no action has moved: its press is at the viewport's (0, 0),
    // the root element without layout.
    const pressed = try harness.send(.perform_actions,
        \\{"actions":[{"type":"pointer","id":"fresh","actions":[{"type":"pointerDown","button":0},{"type":"pointerUp","button":0}]}]}
    );
    defer pressed.deinit();
    try testing.expectEqualStrings("null", try pressed.data());
    const events = try seen(&harness);
    defer testing.allocator.free(events);
    try testing.expect(std.mem.indexOf(u8, events, "pointerdown:html") != null);
    // After Release Actions the sources start again at the origin.
    const released = try harness.send(.release_actions, "{}");
    defer released.deinit();
    _ = try released.data();
    const again = try harness.send(.perform_actions,
        \\{"actions":[{"type":"pointer","id":"fresh","actions":[{"type":"pointerDown","button":0},{"type":"pointerUp","button":0}]}]}
    );
    defer again.deinit();
    _ = try again.data();
}

test "a pointerDown no move placed presses at the viewport's origin: the root element without layout (15.2.3)" {
    try h.onFreshThread(pressesAtTheViewportOrigin);
}

fn originsOfAMove() !void {
    var harness = try h.Harness.start(page);
    defer harness.deinit();
    // No origin: the viewport (15.5 "process a pointer move action" step 6),
    // whose every point is the root element without layout.
    const moved = try harness.send(.perform_actions,
        \\{"actions":[{"type":"pointer","id":"m","actions":[{"type":"pointerMove","x":5,"y":5}]}]}
    );
    defer moved.deinit();
    _ = try moved.data();
    const hovered = try harness.eval("return document.documentElement.matches(':hover');");
    defer testing.allocator.free(hovered);
    try testing.expectEqualStrings("true", hovered);
    // An element origin whose element left the document: stale element
    // reference, when the action is dispatched ("get a WebElement origin").
    const button = try reference(&harness, "#button");
    defer testing.allocator.free(button);
    try harness.browser.current_context.?.runScript("document.getElementById('button').remove();");
    const params = try std.fmt.allocPrint(testing.allocator,
        \\{{"actions":[{{"type":"pointer","id":"m","actions":[{{"type":"pointerMove","origin":{{"{s}":"{s}"}}}}]}}]}}
    , .{ h.element_identifier, button });
    defer testing.allocator.free(params);
    const stale = try harness.send(.perform_actions, params);
    defer stale.deinit();
    try testing.expectEqual(h.ErrorCode.stale_element_reference, try stale.errorCode());
}

test "a pointerMove with no origin is the viewport's; a stale element origin is stale element reference (15.5, 15.6)" {
    try h.onFreshThread(originsOfAMove);
}

/// A pointerMove to `selector`'s element, as Perform Actions parameters.
fn moveTo(harness: *h.Harness, selector: []const u8) !void {
    const element = try reference(harness, selector);
    defer testing.allocator.free(element);
    const params = try std.fmt.allocPrint(testing.allocator,
        \\{{"actions":[{{"type":"pointer","id":"mouse","actions":[{{"type":"pointerMove","x":0,"y":0,"origin":{{"{s}":"{s}"}}}}]}}]}}
    , .{ h.element_identifier, element });
    defer testing.allocator.free(params);
    const moved = try harness.send(.perform_actions, params);
    defer moved.deinit();
    _ = try moved.data();
}

fn mouseOutlivesItsSource() !void {
    var harness = try h.Harness.start(
        \\<!doctype html><body><div id=a>a</div><div id=b>b</div>
        \\<script>
        \\globalThis.seen = [];
        \\for (const type of ['mouseout', 'mouseleave', 'pointerout', 'pointerleave', 'mouseover', 'pointerover'])
        \\  document.addEventListener(type, e => seen.push(type + ':' + e.target.localName + (e.target.id ? '#' + e.target.id : '') + (a.matches(':hover') ? ' a:hover' : '') + (b.matches(':hover') ? ' b:hover' : '')), true);
        \\</script>
        \\</body>
    );
    defer harness.deinit();
    try moveTo(&harness, "#a");
    const first = try seen(&harness);
    defer testing.allocator.free(first);
    // Release Actions resets the input state - the sources - and the mouse
    // stays where it was: a browser's element under the mouse is its own
    // (Blink's EventHandler last node under the mouse, Gecko's
    // EventStateManager), not WebDriver's. wptrunner releases before every
    // action sequence after a test's first, and css/selectors/
    // hover-boundary-events.html moves from #a to #b across that release.
    const released = try harness.send(.release_actions, "{}");
    defer released.deinit();
    _ = try released.data();
    const still = try harness.eval("return a.matches(':hover');");
    defer testing.allocator.free(still);
    try testing.expectEqualStrings("true", still);
    try moveTo(&harness, "#b");
    const events = try seen(&harness);
    defer testing.allocator.free(events);
    // The boundary events leave #a, with :hover already on #b.
    try testing.expect(std.mem.indexOf(u8, events, "pointerout:div#a b:hover") != null);
    try testing.expect(std.mem.indexOf(u8, events, "mouseout:div#a b:hover") != null);
    try testing.expect(std.mem.indexOf(u8, events, "mouseleave:div#a b:hover") != null);
    try testing.expect(std.mem.indexOf(u8, events, "mouseover:div#b b:hover") != null);
}

test "the mouse stays over its element across Release Actions: the next move leaves it with boundary events (15.8)" {
    try h.onFreshThread(mouseOutlivesItsSource);
}
