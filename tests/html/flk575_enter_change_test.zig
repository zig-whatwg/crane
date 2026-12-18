//! Lane flk575 (GitHub #516, #575): Enter in a text field commits the
//! user's edit - change fires, when the value changed since the last
//! change, in the keypress's default action, before implicit submission,
//! and with no form too. Blink HTMLInputElement::DefaultEventHandler
//! (DispatchFormControlChangeEvent, then SubmitImplicitly), Gecko
//! HTMLInputElement::PostHandleEvent (eKeyPress NS_VK_RETURN:
//! FireChangeEventIfNeeded, then MaybeSubmitForm) and WebKit
//! HTMLInputElement::defaultEventHandler (dispatchFormControlChangeEvent,
//! then submitImplicitly) all do; Crane fired change only at the focus
//! update, so an app that takes the field's value from change (TodoMVC
//! javascript-es5/-es6, AngularDart's ng-model) saw nothing on Enter.
//! And Enter is a line break whatever text it carries (GitHub #581): CDP,
//! Puppeteer and Playwright send it with "\r", which Crane typed as that
//! character - "insertText" events in an input, "\r" in a textarea - where
//! Chrome gives a textarea "insertLineBreak" and "\n", an input nothing.
const std = @import("std");
const html = @import("html");
const runtime = @import("runtime");
const helpers = @import("edges_node_holders_helpers.zig");

const user_input = html.user_input;

fn documentOf(page: helpers.Page) !*runtime.Instance {
    const context = page.browser.current_context orelse return error.NoPage;
    return context.document_instance orelse error.NoDocument;
}

/// Enter as CDP's Input.dispatchKeyEvent sends it (keyDown with its text
/// "\r", then keyUp) and as a keyboard presses it.
fn pressEnter(page: helpers.Page) !void {
    var keyboard: user_input.Keyboard = .{};
    const document = try documentOf(page);
    const enter: user_input.Key = .{ .key = "Enter", .code = "Enter", .key_code = 13, .text = "\r" };
    user_input.keyDown(&keyboard, document, enter, .{});
    user_input.keyUp(&keyboard, document, enter, .{});
}

/// Committed text into the focused control, as CDP's Input.insertText
/// puts it there.
fn insertText(page: helpers.Page, text: []const u8) !void {
    const document = try documentOf(page);
    try std.testing.expectEqual(@as(?bool, true), user_input.execInsertIntoTextControl(document, text, "insertText"));
}

fn typeKey(page: helpers.Page, character: []const u8) !void {
    var keyboard: user_input.Keyboard = .{};
    const document = try documentOf(page);
    user_input.keyDown(&keyboard, document, .{ .key = character, .text = character }, .{});
    user_input.keyUp(&keyboard, document, .{ .key = character, .text = character }, .{});
}

fn expectScript(page: helpers.Page, source: []const u8, expected: []const u8) !void {
    const actual = try page.evaluate(source);
    defer std.testing.allocator.free(actual);
    std.testing.expectEqualStrings(expected, actual) catch |err| {
        std.debug.print("{s}\n", .{source});
        return err;
    };
}

/// Every event the field and its form see, in order, with an input event's
/// inputType in parentheses and the field's value where it has one; the
/// form's submit is cancelled (no navigation).
const record_events =
    \\globalThis.events = [];
    \\const record = (e) => events.push(e.type + (e.inputType ? '(' + e.inputType + ')' : '') + (e.target.localName === 'input' || e.target.localName === 'textarea' ? ':' + e.target.value : ''));
    \\for (const type of ['keydown', 'keypress', 'beforeinput', 'input', 'change', 'keyup', 'submit', 'blur']) document.addEventListener(type, record, true);
    \\document.addEventListener('submit', (e) => e.preventDefault());
;

fn enterInFormCommitsBeforeSubmission() !void {
    const page = try helpers.Page.open();
    defer page.close();
    try page.run("document.body.innerHTML = '<form><input id=i></form>';" ++ record_events ++ "document.getElementById('i').focus();");
    try insertText(page, "Buy milk");
    try pressEnter(page);
    // keydown, keypress, then the commit, then the implicit submission (the
    // form has one field and no submit button: it is submitted).
    try expectScript(page, "events.join(',')", "beforeinput(insertText):,input(insertText):Buy milk,keydown:Buy milk,keypress:Buy milk,beforeinput(insertLineBreak):Buy milk,change:Buy milk,submit,keyup:Buy milk");
    // Nothing changed since that change: a second Enter submits again and
    // commits nothing.
    try page.run("events.length = 0;");
    try pressEnter(page);
    try expectScript(page, "events.join(',')", "keydown:Buy milk,keypress:Buy milk,beforeinput(insertLineBreak):Buy milk,submit,keyup:Buy milk");
    // A new edit is a new change; the blur after it commits nothing more.
    try page.run("events.length = 0;");
    try typeKey(page, "!");
    try pressEnter(page);
    try page.run("document.getElementById('i').blur();");
    try expectScript(page, "events.join(',')", "keydown:Buy milk,keypress:Buy milk,beforeinput(insertText):Buy milk,input(insertText):Buy milk!,keyup:Buy milk!,keydown:Buy milk!,keypress:Buy milk!,beforeinput(insertLineBreak):Buy milk!,change:Buy milk!,submit,keyup:Buy milk!,blur:Buy milk!");
}

test "Enter in a text field in a form fires change before the implicit submission, once per edit" {
    try helpers.onFreshThread(enterInFormCommitsBeforeSubmission);
}

fn enterWithNoFormCommits() !void {
    const page = try helpers.Page.open();
    defer page.close();
    try page.run("document.body.innerHTML = '<input id=i>';" ++ record_events ++ "document.getElementById('i').focus();");
    try insertText(page, "Walk the dog");
    try pressEnter(page);
    try expectScript(page, "events.join(',')", "beforeinput(insertText):,input(insertText):Walk the dog,keydown:Walk the dog,keypress:Walk the dog,beforeinput(insertLineBreak):Walk the dog,change:Walk the dog,keyup:Walk the dog");
    // The edit is committed: leaving the field fires no second change.
    try page.run("events.length = 0; document.getElementById('i').blur();");
    try expectScript(page, "events.join(',')", "blur:Walk the dog");
}

test "Enter in a text field with no form fires change, and the blur after it fires none" {
    try helpers.onFreshThread(enterWithNoFormCommits);
}

fn enterCommitsNothingTheUserDidNotChange() !void {
    const page = try helpers.Page.open();
    defer page.close();
    try page.run("document.body.innerHTML = '<input id=i value=a><textarea id=t></textarea>';" ++ record_events ++ "document.getElementById('i').focus();");
    // A value only script set is no user edit: no change. And Enter types
    // nothing into an input - no input event, and its beforeinput is
    // "insertLineBreak", never "insertText" of its "\r" (#581, #593).
    try page.run("document.getElementById('i').value = 'b';");
    try pressEnter(page);
    try expectScript(page, "events.join(',')", "keydown:b,keypress:b,beforeinput(insertLineBreak):b,keyup:b");
    // A textarea's Enter is a line break, whatever text the key carries
    // ("\r" here, as CDP sends it: never typed as that character; GitHub
    // #581), and not a commit: no change until it loses focus. (The input's
    // blur, as the textarea takes the focus, commits nothing either: script
    // set its value.)
    try page.run("events.length = 0; document.getElementById('t').focus();");
    try insertText(page, "x");
    try pressEnter(page);
    try expectScript(page, "events.join(',')", "blur:b,beforeinput(insertText):,input(insertText):x,keydown:x,keypress:x,beforeinput(insertLineBreak):x,input(insertLineBreak):x\n,keyup:x\n");
    try page.run("events.length = 0; document.getElementById('t').blur();");
    try expectScript(page, "events.join(',')", "change:x\n,blur:x\n");
}

test "Enter commits no value only script set, and a textarea's Enter is no commit" {
    try helpers.onFreshThread(enterCommitsNothingTheUserDidNotChange);
}

fn changeListenerThatRemovesTheFieldStopsTheSubmission() !void {
    const page = try helpers.Page.open();
    defer page.close();
    try page.run("document.body.innerHTML = '<form id=f><input id=i></form>';" ++ record_events ++
        \\const i = document.getElementById('i');
        \\i.addEventListener('change', () => i.setAttribute('form', 'no-such-form'));
        \\i.focus();
    );
    try insertText(page, "Write it");
    try pressEnter(page);
    // The change ran first; its listener left the field with no form owner
    // (a form attribute naming no form), so nothing is submitted (Blink and
    // WebKit: "Form may never have been present, or may have been destroyed
    // by code responding to the change event").
    try expectScript(page, "events.join(',')", "beforeinput(insertText):,input(insertText):Write it,keydown:Write it,keypress:Write it,beforeinput(insertLineBreak):Write it,change:Write it,keyup:Write it");
}

test "a change listener that leaves the field with no form owner stops the implicit submission" {
    try helpers.onFreshThread(changeListenerThatRemovesTheFieldStopsTheSubmission);
}
