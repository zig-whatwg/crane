//! WebDriver 12.1-12.3: web element and shadow root references and element
//! retrieval, run by the remote end (src/webdriver) on its Browser's thread.
//! A reference names a node weakly, is known only in the navigable it was
//! made in, and goes stale with its node's connection or its document
//! (W3C WebDriver, 12 "get a known element", "is stale").
const std = @import("std");
const testing = std.testing;
const h = @import("harness.zig");

const page =
    \\<!doctype html><body>
    \\<p id=first class=item>one</p><p class=item>two</p>
    \\<div id=host></div>
    \\<a href=/x>  Link text  </a>
    \\<input id=field>
    \\<script>
    \\const root = document.getElementById('host').attachShadow({mode: 'closed'});
    \\root.innerHTML = '<span class=inner>in</span><span class=inner>side</span>';
    \\</script>
    \\</body>
;

fn findOne(harness: *h.Harness, using: []const u8, value: []const u8) ![]u8 {
    var params: std.Io.Writer.Allocating = .init(testing.allocator);
    defer params.deinit();
    try params.writer.print("{{\"using\":\"{s}\",\"value\":", .{using});
    try std.json.Stringify.encodeJsonString(value, .{}, &params.writer);
    try params.writer.writeByte('}');
    const answer = try harness.send(.find_element, params.written());
    defer answer.deinit();
    return h.referenceOf(try answer.data(), h.element_identifier);
}

fn findsByEachStrategy() !void {
    var harness = try h.Harness.start(page);
    defer harness.deinit();

    // Find Elements, CSS: every match, in tree order, as reference objects.
    const all = try harness.send(.find_elements, "{\"using\":\"css selector\",\"value\":\".item\"}");
    defer all.deinit();
    const parsed = try std.json.parseFromSlice(std.json.Value, testing.allocator, try all.data(), .{});
    defer parsed.deinit();
    try testing.expectEqual(@as(usize, 2), parsed.value.array.items.len);
    try testing.expect(parsed.value.array.items[0].object.get(h.element_identifier) != null);

    // The same element always gets the same reference.
    const a = try findOne(&harness, "css selector", "#first");
    defer testing.allocator.free(a);
    const b = try findOne(&harness, "css selector", ".item");
    defer testing.allocator.free(b);
    try testing.expectEqualStrings(a, b);

    // Tag name, link text (trimmed rendered text), partial link text, XPath.
    const by_tag = try findOne(&harness, "tag name", "input");
    defer testing.allocator.free(by_tag);
    const by_link = try findOne(&harness, "link text", "Link text");
    defer testing.allocator.free(by_link);
    const by_partial = try findOne(&harness, "partial link text", "ink te");
    defer testing.allocator.free(by_partial);
    try testing.expectEqualStrings(by_link, by_partial);
    const by_xpath = try findOne(&harness, "xpath", "//input[@id='field']");
    defer testing.allocator.free(by_xpath);
    try testing.expectEqualStrings(by_tag, by_xpath);

    // Find Element with no match: no such element; Find Elements: [].
    const none = try harness.send(.find_element, "{\"using\":\"css selector\",\"value\":\"#missing\"}");
    defer none.deinit();
    try testing.expectEqual(h.ErrorCode.no_such_element, try none.errorCode());
    const empty = try harness.send(.find_elements, "{\"using\":\"css selector\",\"value\":\"#missing\"}");
    defer empty.deinit();
    try testing.expectEqualStrings("[]", try empty.data());

    // A selector that does not parse: invalid selector; an unknown strategy:
    // invalid argument.
    const bad = try harness.send(.find_elements, "{\"using\":\"css selector\",\"value\":\"p[\"}");
    defer bad.deinit();
    try testing.expectEqual(h.ErrorCode.invalid_selector, try bad.errorCode());
    const unknown = try harness.send(.find_elements, "{\"using\":\"id\",\"value\":\"first\"}");
    defer unknown.deinit();
    try testing.expectEqual(h.ErrorCode.invalid_argument, try unknown.errorCode());
}

test "Find Element(s) by each location strategy (12.3.1-12.3.3)" {
    try h.onFreshThread(findsByEachStrategy);
}

fn findsFromElementsAndShadowRoots() !void {
    var harness = try h.Harness.start(page);
    defer harness.deinit();

    // Get Element Shadow Root: a closed root too - WebDriver reads the
    // element's shadow root, not the shadowRoot getter.
    const host = try findOne(&harness, "css selector", "#host");
    defer testing.allocator.free(host);
    const shadow_answer = try harness.sendTo(.get_element_shadow_root, host, "{}");
    defer shadow_answer.deinit();
    const shadow = try h.referenceOf(try shadow_answer.data(), h.shadow_identifier);
    defer testing.allocator.free(shadow);

    // Find Elements From Shadow Root: the root's own tree.
    const inner = try harness.sendTo(.find_elements_from_shadow_root, shadow, "{\"using\":\"css selector\",\"value\":\".inner\"}");
    defer inner.deinit();
    const parsed = try std.json.parseFromSlice(std.json.Value, testing.allocator, try inner.data(), .{});
    defer parsed.deinit();
    try testing.expectEqual(@as(usize, 2), parsed.value.array.items.len);
    // The document's search does not reach into it.
    const outside = try harness.send(.find_elements, "{\"using\":\"css selector\",\"value\":\".inner\"}");
    defer outside.deinit();
    try testing.expectEqualStrings("[]", try outside.data());

    // An element with no shadow root: no such shadow root.
    const first = try findOne(&harness, "css selector", "#first");
    defer testing.allocator.free(first);
    const no_root = try harness.sendTo(.get_element_shadow_root, first, "{}");
    defer no_root.deinit();
    try testing.expectEqual(h.ErrorCode.no_such_shadow_root, try no_root.errorCode());

    // Find Element From Element: the element's descendants only.
    const body = try findOne(&harness, "css selector", "body");
    defer testing.allocator.free(body);
    const from_body = try harness.sendTo(.find_element_from_element, body, "{\"using\":\"css selector\",\"value\":\"#first\"}");
    defer from_body.deinit();
    const again = try h.referenceOf(try from_body.data(), h.element_identifier);
    defer testing.allocator.free(again);
    try testing.expectEqualStrings(first, again);
    const from_first = try harness.sendTo(.find_elements_from_element, first, "{\"using\":\"css selector\",\"value\":\"p\"}");
    defer from_first.deinit();
    try testing.expectEqualStrings("[]", try from_first.data());

    // Get Active Element: the focused element, else the body.
    _ = try harness.browser.current_context.?.runScript("document.getElementById('field').focus();");
    const active = try harness.send(.get_active_element, "{}");
    defer active.deinit();
    const active_id = try h.referenceOf(try active.data(), h.element_identifier);
    defer testing.allocator.free(active_id);
    const field = try findOne(&harness, "css selector", "#field");
    defer testing.allocator.free(field);
    try testing.expectEqualStrings(field, active_id);
}

test "Find from an element and from a shadow root; Get Element Shadow Root; Get Active Element (12.2, 12.3.4-12.3.9)" {
    try h.onFreshThread(findsFromElementsAndShadowRoots);
}

fn referencesGoStaleAndUnknownOnesAreNotFound() !void {
    var harness = try h.Harness.start(page);
    defer harness.deinit();
    const first = try findOne(&harness, "css selector", "#first");
    defer testing.allocator.free(first);

    // A reference no command made: no such element.
    const made_up = try harness.sendTo(.find_elements_from_element, "not-a-reference", "{\"using\":\"css selector\",\"value\":\"p\"}");
    defer made_up.deinit();
    try testing.expectEqual(h.ErrorCode.no_such_element, try made_up.errorCode());

    // Removed from its document: stale element reference.
    const context = harness.browser.current_context.?;
    try context.runScript("globalThis.weakFirst = new WeakRef(document.getElementById('first')); document.getElementById('first').remove();");
    const stale = try harness.sendTo(.find_elements_from_element, first, "{\"using\":\"css selector\",\"value\":\"p\"}");
    defer stale.deinit();
    try testing.expectEqual(h.ErrorCode.stale_element_reference, try stale.errorCode());

    // The store holds no node alive (a weak map): the element is collected
    // once script lets it go, and its reference is still stale.
    harness.settle();
    try context.runScript("TestUtils.gc(); TestUtils.gc();");
    harness.settle();
    const gone = try context.evaluateScriptToString("String(weakFirst.deref() === undefined)", testing.allocator);
    defer testing.allocator.free(gone);
    try testing.expectEqualStrings("true", gone);
    const collected = try harness.sendTo(.find_elements_from_element, first, "{\"using\":\"css selector\",\"value\":\"p\"}");
    defer collected.deinit();
    try testing.expectEqual(h.ErrorCode.stale_element_reference, try collected.errorCode());
}

test "a reference no command made is no such element; a removed or collected element's is stale (12 get a known element)" {
    try h.onFreshThread(referencesGoStaleAndUnknownOnesAreNotFound);
}
