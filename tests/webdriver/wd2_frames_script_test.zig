//! WebDriver 11.6-11.7 (Switch To Frame, Switch To Parent Frame) and 13.2
//! (Execute Script, Execute Async Script, with JSON deserialize of the
//! arguments and JSON clone of the result), run by the remote end
//! (src/webdriver) on its Browser's thread.
const std = @import("std");
const testing = std.testing;
const h = @import("harness.zig");

const page =
    \\<!doctype html><body>
    \\<p id=top>top</p>
    \\<iframe id=child srcdoc="<p id=inner>inner</p><iframe id=grandchild srcdoc='<b id=deep>deep</b>'></iframe>"></iframe>
    \\<div id=plain></div>
    \\</body>
;

fn elementReference(harness: *h.Harness, selector: []const u8) ![]u8 {
    var params: std.Io.Writer.Allocating = .init(testing.allocator);
    defer params.deinit();
    try params.writer.writeAll("{\"using\":\"css selector\",\"value\":");
    try std.json.Stringify.encodeJsonString(selector, .{}, &params.writer);
    try params.writer.writeByte('}');
    const answer = try harness.send(.find_element, params.written());
    defer answer.deinit();
    return h.referenceOf(try answer.data(), h.element_identifier);
}

fn switchToFrame(harness: *h.Harness, element: []const u8) !h.Answer {
    const params = try std.fmt.allocPrint(testing.allocator, "{{\"id\":{{\"{s}\":\"{s}\"}}}}", .{ h.element_identifier, element });
    defer testing.allocator.free(params);
    return harness.send(.switch_to_frame, params);
}

fn switchesIntoFramesAndBack() !void {
    var harness = try h.Harness.start(page);
    defer harness.deinit();

    // By element: the iframe's content navigable becomes current.
    const child = try elementReference(&harness, "#child");
    defer testing.allocator.free(child);
    const into_child = try switchToFrame(&harness, child);
    defer into_child.deinit();
    try testing.expectEqualStrings("null", try into_child.data());
    const inner = try harness.send(.find_element, "{\"using\":\"css selector\",\"value\":\"#inner\"}");
    defer inner.deinit();
    _ = try inner.data();
    // A reference made in the parent is not known in the child.
    const from_parent = try harness.sendTo(.find_elements_from_element, child, "{\"using\":\"css selector\",\"value\":\"p\"}");
    defer from_parent.deinit();
    try testing.expectEqual(h.ErrorCode.no_such_element, try from_parent.errorCode());

    // By index: the current window's child at that index.
    const by_index = try harness.send(.switch_to_frame, "{\"id\":0}");
    defer by_index.deinit();
    try testing.expectEqualStrings("null", try by_index.data());
    const deep = try harness.send(.find_element, "{\"using\":\"css selector\",\"value\":\"#deep\"}");
    defer deep.deinit();
    _ = try deep.data();
    const no_index = try harness.send(.switch_to_frame, "{\"id\":0}");
    defer no_index.deinit();
    try testing.expectEqual(h.ErrorCode.no_such_frame, try no_index.errorCode());

    // Switch To Parent Frame, twice: the child, then the top.
    const up = try harness.send(.switch_to_parent_frame, "{}");
    defer up.deinit();
    _ = try up.data();
    const inner_again = try harness.send(.find_element, "{\"using\":\"css selector\",\"value\":\"#inner\"}");
    defer inner_again.deinit();
    _ = try inner_again.data();
    const up_again = try harness.send(.switch_to_parent_frame, "{}");
    defer up_again.deinit();
    _ = try up_again.data();
    const top = try harness.send(.find_element, "{\"using\":\"css selector\",\"value\":\"#top\"}");
    defer top.deinit();
    _ = try top.data();
    // At the top already: still success.
    const at_top = try harness.send(.switch_to_parent_frame, "{}");
    defer at_top.deinit();
    try testing.expectEqualStrings("null", try at_top.data());

    // id null: the current top-level browsing context.
    const in_again = try switchToFrame(&harness, child);
    defer in_again.deinit();
    _ = try in_again.data();
    const to_top = try harness.send(.switch_to_frame, "{\"id\":null}");
    defer to_top.deinit();
    _ = try to_top.data();
    const top_again = try harness.send(.find_element, "{\"using\":\"css selector\",\"value\":\"#top\"}");
    defer top_again.deinit();
    _ = try top_again.data();

    // An element that is no frame: no such frame; a string id: invalid
    // argument.
    const plain = try elementReference(&harness, "#plain");
    defer testing.allocator.free(plain);
    const not_frame = try switchToFrame(&harness, plain);
    defer not_frame.deinit();
    try testing.expectEqual(h.ErrorCode.no_such_frame, try not_frame.errorCode());
    const string_id = try harness.send(.switch_to_frame, "{\"id\":\"child\"}");
    defer string_id.deinit();
    try testing.expectEqual(h.ErrorCode.invalid_argument, try string_id.errorCode());
}

test "Switch To Frame by element, index and null; Switch To Parent Frame (11.6, 11.7)" {
    try h.onFreshThread(switchesIntoFramesAndBack);
}

fn clonesResultsAndDeserializesArguments() !void {
    var harness = try h.Harness.start(page);
    defer harness.deinit();

    // Primitives, arrays and plain objects; undefined is null.
    const values = try harness.eval("return [1, 'two', true, null, undefined, {a: [2.5]}];");
    defer testing.allocator.free(values);
    try testing.expectEqualStrings("[1,\"two\",true,null,null,{\"a\":[2.5]}]", values);

    // `this` is the window; the body is a function body (its own return).
    const this_is_window = try harness.eval("return this === window && typeof arguments;");
    defer testing.allocator.free(this_is_window);
    try testing.expectEqualStrings("\"object\"", this_is_window);

    // An element is a web element reference; a collection an array of them.
    const element = try harness.eval("return document.getElementById('top');");
    defer testing.allocator.free(element);
    const reference = try h.referenceOf(element, h.element_identifier);
    defer testing.allocator.free(reference);
    const found = try elementReference(&harness, "#top");
    defer testing.allocator.free(found);
    try testing.expectEqualStrings(found, reference);
    const list = try harness.eval("return document.querySelectorAll('p, div');");
    defer testing.allocator.free(list);
    const parsed = try std.json.parseFromSlice(std.json.Value, testing.allocator, list, .{});
    defer parsed.deinit();
    try testing.expectEqual(@as(usize, 2), parsed.value.array.items.len);

    // The top-level window is a window reference; a frame's a frame one.
    const window = try harness.eval("return window;");
    defer testing.allocator.free(window);
    const handle = try h.referenceOf(window, h.window_identifier);
    defer testing.allocator.free(handle);
    const frame = try harness.eval("return document.getElementById('child').contentWindow;");
    defer testing.allocator.free(frame);
    const frame_handle = try h.referenceOf(frame, h.frame_identifier);
    defer testing.allocator.free(frame_handle);

    // toJSON is called; a cycle is a javascript error.
    const dated = try harness.eval("return {toJSON() { return 'json'; }};");
    defer testing.allocator.free(dated);
    try testing.expectEqualStrings("\"json\"", dated);
    const cyclic = try harness.send(.execute_script, "{\"script\":\"const o = {}; o.o = o; return o;\",\"args\":[]}");
    defer cyclic.deinit();
    try testing.expectEqual(h.ErrorCode.javascript_error, try cyclic.errorCode());

    // Arguments: JSON values, element references as their elements, a
    // window reference as the window.
    const args = try std.fmt.allocPrint(testing.allocator,
        \\{{"script":"return [arguments[0].id, arguments[1].n, arguments[2] === window, arguments.length];","args":[{{"{s}":"{s}"}},{{"n":[3]}},{{"{s}":"{s}"}}]}}
    , .{ h.element_identifier, found, h.window_identifier, handle });
    defer testing.allocator.free(args);
    const echoed = try harness.send(.execute_script, args);
    defer echoed.deinit();
    try testing.expectEqualStrings("[\"top\",[3],true,3]", try echoed.data());

    // An unknown element reference in the arguments: no such element.
    const unknown = try std.fmt.allocPrint(testing.allocator, "{{\"script\":\"return 1;\",\"args\":[{{\"{s}\":\"nope\"}}]}}", .{h.element_identifier});
    defer testing.allocator.free(unknown);
    const unknown_answer = try harness.send(.execute_script, unknown);
    defer unknown_answer.deinit();
    try testing.expectEqual(h.ErrorCode.no_such_element, try unknown_answer.errorCode());

    // A throw is a javascript error; a promise is awaited.
    const thrown = try harness.send(.execute_script, "{\"script\":\"throw new Error('boom');\",\"args\":[]}");
    defer thrown.deinit();
    try testing.expectEqual(h.ErrorCode.javascript_error, try thrown.errorCode());
    const awaited = try harness.eval("return new Promise(resolve => setTimeout(() => resolve('later'), 10));");
    defer testing.allocator.free(awaited);
    try testing.expectEqualStrings("\"later\"", awaited);

    // Script runs in the current browsing context's window: a frame's after
    // Switch To Frame.
    const child = try elementReference(&harness, "#child");
    defer testing.allocator.free(child);
    const into = try switchToFrame(&harness, child);
    defer into.deinit();
    _ = try into.data();
    const where = try harness.eval("return document.getElementById('inner').textContent;");
    defer testing.allocator.free(where);
    try testing.expectEqualStrings("\"inner\"", where);
}

test "Execute Script: JSON clone of results, JSON deserialize of arguments, this and the current browsing context (13.2.1)" {
    try h.onFreshThread(clonesResultsAndDeserializesArguments);
}

fn runsAsyncScripts() !void {
    var harness = try h.Harness.start(page);
    defer harness.deinit();

    // The resolving function is the last argument; its first argument is
    // the result.
    const called = try harness.send(.execute_async_script, "{\"script\":\"const done = arguments[arguments.length - 1]; setTimeout(() => done({got: arguments[0]}), 5);\",\"args\":[7]}");
    defer called.deinit();
    try testing.expectEqualStrings("{\"got\":7}", try called.data());

    // A returned thenable settles it too; a rejection is a javascript error.
    const thenable = try harness.send(.execute_async_script, "{\"script\":\"return Promise.resolve('then');\",\"args\":[]}");
    defer thenable.deinit();
    try testing.expectEqualStrings("\"then\"", try thenable.data());
    const rejected = try harness.send(.execute_async_script, "{\"script\":\"return Promise.reject(new Error('no'));\",\"args\":[]}");
    defer rejected.deinit();
    try testing.expectEqual(h.ErrorCode.javascript_error, try rejected.errorCode());

    // Never called back: script timeout, after the session's script timeout.
    const parsed = try std.json.parseFromSlice(std.json.Value, testing.allocator, "{\"script\":\"\",\"args\":[]}", .{});
    defer parsed.deinit();
    const timed_out = try harness.call(.{ .command = .execute_async_script, .parameters = parsed.value, .timeouts = .{ .script = 50 } });
    defer timed_out.deinit();
    try testing.expectEqual(h.ErrorCode.script_timeout, try timed_out.errorCode());

    // A missing or non-array args: invalid argument.
    const no_args = try harness.send(.execute_async_script, "{\"script\":\"\"}");
    defer no_args.deinit();
    try testing.expectEqual(h.ErrorCode.invalid_argument, try no_args.errorCode());
}

test "Execute Async Script: the resolving function, a returned thenable, a rejection and the script timeout (13.2.2)" {
    try h.onFreshThread(runsAsyncScripts);
}

fn noLongerOpenIsNoSuchWindow() !void {
    var harness = try h.Harness.start(page);
    defer harness.deinit();
    const child = try elementReference(&harness, "#child");
    defer testing.allocator.free(child);
    const into = try switchToFrame(&harness, child);
    defer into.deinit();
    _ = try into.data();
    // The current browsing context's frame is removed: no such window.
    try harness.browser.current_context.?.runScript("document.getElementById('child').remove();");
    harness.settle();
    const gone = try harness.send(.find_elements, "{\"using\":\"css selector\",\"value\":\"p\"}");
    defer gone.deinit();
    try testing.expectEqual(h.ErrorCode.no_such_window, try gone.errorCode());
    const script = try harness.send(.execute_script, "{\"script\":\"return 1;\",\"args\":[]}");
    defer script.deinit();
    try testing.expectEqual(h.ErrorCode.no_such_window, try script.errorCode());
    // Switch To Parent Frame still reaches the top (its parent is open).
    const up = try harness.send(.switch_to_parent_frame, "{}");
    defer up.deinit();
    _ = try up.data();
    const top = try harness.send(.find_element, "{\"using\":\"css selector\",\"value\":\"#top\"}");
    defer top.deinit();
    _ = try top.data();
}

test "a current browsing context that is no longer open answers no such window" {
    try h.onFreshThread(noLongerOpenIsNoSuchWindow);
}
