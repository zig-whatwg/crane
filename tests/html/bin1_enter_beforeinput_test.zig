//! Lane bin1 (GitHub #593): Enter in a single-line text field fires
//! beforeinput "insertLineBreak" - cancelable, data null - before the
//! commit (change) and the implicit submission, with no input event, since
//! nothing is inserted. Chrome 159 and Firefox 161 both fire it (CDP
//! Input.dispatchKeyEvent and WebDriver BiDi key actions, 2026-12-17);
//! Crane fired none, so a page that takes Enter for itself through
//! beforeinput (a chat input, an editor built on an input) saw nothing.
//! A canceled beforeinput cancels Enter's whole default action - no change,
//! no implicit submission, the edit left for the blur to commit - as in
//! Chrome (Blink EditorCommand::Execute: a key binding's beforeinput,
//! canceled, ends the InsertNewline command before its textInput "\n"
//! reaches HTMLInputElement::DefaultEventHandler); Firefox fires change and
//! submits anyway. A readonly field fires no beforeinput and still submits,
//! in both. A textarea's Enter stays "insertLineBreak" and a line break
//! (GitHub #581).
const std = @import("std");
const html = @import("html");
const runtime = @import("runtime");
const helpers = @import("edges_node_holders_helpers.zig");

const user_input = html.user_input;

fn documentOf(page: helpers.Page) !*runtime.Instance {
    const context = page.browser.current_context orelse return error.NoPage;
    return context.document_instance orelse error.NoDocument;
}

/// A key as CDP's Input.dispatchKeyEvent sends it (keyDown with its text,
/// then keyUp) and as a keyboard presses it.
fn press(page: helpers.Page, key: user_input.Key) !void {
    var keyboard: user_input.Keyboard = .{};
    const document = try documentOf(page);
    user_input.keyDown(&keyboard, document, key, .{});
    user_input.keyUp(&keyboard, document, key, .{});
}

const enter: user_input.Key = .{ .key = "Enter", .code = "Enter", .key_code = 13, .text = "\r" };

fn typeKey(page: helpers.Page, character: []const u8) !void {
    try press(page, .{ .key = character, .text = character });
}

fn expectScript(page: helpers.Page, source: []const u8, expected: []const u8) !void {
    const actual = try page.evaluate(source);
    defer std.testing.allocator.free(actual);
    std.testing.expectEqualStrings(expected, actual) catch |err| {
        std.debug.print("{s}\n", .{source});
        return err;
    };
}

/// Every event the field, its form and the document see, in order: a
/// beforeinput or input with its inputType, data and cancelable flag; the
/// field's value after each; a click with its target's id. The form's
/// submit is cancelled (no navigation). `cancelEnter()` arms a listener
/// that cancels the next beforeinput.
const record_events =
    \\globalThis.events = [];
    \\const record = (e) => {
    \\  const t = e.target;
    \\  let s = e.type;
    \\  if (e.inputType !== undefined) s += '(' + e.inputType + ',' + JSON.stringify(e.data) + ',' + e.cancelable + ')';
    \\  if (e.type === 'click') s += '@' + t.id;
    \\  const f = document.getElementById('i');
    \\  if (f) s += ':' + JSON.stringify(f.value);
    \\  events.push(s);
    \\};
    \\for (const type of ['keydown', 'keypress', 'beforeinput', 'input', 'change', 'click', 'submit', 'keyup', 'blur']) document.addEventListener(type, record, true);
    \\document.addEventListener('submit', (e) => e.preventDefault());
    \\globalThis.cancelEnter = () => document.addEventListener('beforeinput', (e) => e.preventDefault(), { capture: true, once: true });
;

fn openWith(markup: []const u8) !helpers.Page {
    const page = try helpers.Page.open();
    errdefer page.close();
    var buffer: [512]u8 = undefined;
    try page.run(try std.fmt.bufPrint(&buffer, "document.body.innerHTML = '{s}';", .{markup}));
    try page.run(record_events ++ "document.getElementById('i').focus();");
    return page;
}

/// Type "x", clear the log, press Enter.
fn typeThenEnter(page: helpers.Page, character: []const u8) !void {
    try typeKey(page, character);
    try page.run("events.length = 0;");
    try press(page, enter);
}

fn enterFiresBeforeInputBeforeTheCommitAndSubmission() !void {
    // An input in a form: keydown, keypress, beforeinput insertLineBreak
    // (cancelable, data null), the commit, the implicit submission (one
    // field, no submit button: the form is submitted), no input event.
    {
        const page = try openWith("<form id=f><input id=i></form>");
        defer page.close();
        try typeThenEnter(page, "x");
        try expectScript(page, "events.join(',')",
            \\keydown:"x",keypress:"x",beforeinput(insertLineBreak,null,true):"x",change:"x",submit:"x",keyup:"x"
        );
    }
    // With a submit button, the implicit submission is its click.
    {
        const page = try openWith("<form id=f><input id=i><button id=b>Go</button></form>");
        defer page.close();
        try typeThenEnter(page, "x");
        try expectScript(page, "events.join(',')",
            \\keydown:"x",keypress:"x",beforeinput(insertLineBreak,null,true):"x",change:"x",click@b:"x",submit:"x",keyup:"x"
        );
    }
    // With no form, the commit alone.
    {
        const page = try openWith("<input id=i>");
        defer page.close();
        try typeThenEnter(page, "x");
        try expectScript(page, "events.join(',')",
            \\keydown:"x",keypress:"x",beforeinput(insertLineBreak,null,true):"x",change:"x",keyup:"x"
        );
    }
}

test "Enter in a text field fires a cancelable beforeinput insertLineBreak before change and the implicit submission, and no input" {
    try helpers.onFreshThread(enterFiresBeforeInputBeforeTheCommitAndSubmission);
}

fn everyTextFieldFiresIt() !void {
    // Every text field with an editable value (Chrome and Firefox both fire
    // it in each of these). A second Enter, with nothing changed since the
    // last change, fires it again and commits nothing.
    inline for (.{ .{ "search", "x", "\"x\"" }, .{ "email", "x", "\"x\"" }, .{ "number", "5", "\"5\"" }, .{ "password", "x", "\"x\"" }, .{ "tel", "x", "\"x\"" }, .{ "url", "x", "\"x\"" } }) |case| {
        const page = try openWith("<input id=i type=" ++ case[0] ++ ">");
        defer page.close();
        try typeThenEnter(page, case[1]);
        try expectScript(page, "events.join(',')", "keydown:" ++ case[2] ++ ",keypress:" ++ case[2] ++ ",beforeinput(insertLineBreak,null,true):" ++ case[2] ++ ",change:" ++ case[2] ++ ",keyup:" ++ case[2]);
        try page.run("events.length = 0;");
        try press(page, enter);
        try expectScript(page, "events.join(',')", "keydown:" ++ case[2] ++ ",keypress:" ++ case[2] ++ ",beforeinput(insertLineBreak,null,true):" ++ case[2] ++ ",keyup:" ++ case[2]);
    }
}

test "every single-line text field fires beforeinput insertLineBreak on Enter, with or without an edit to commit" {
    try helpers.onFreshThread(everyTextFieldFiresIt);
}

fn canceledBeforeInputCancelsEnter() !void {
    // In a form: the canceled beforeinput is the last thing Enter does - no
    // change, no implicit submission (Chrome; Blink's canceled key-binding
    // command never dispatches its textInput "\n").
    {
        const page = try openWith("<form id=f><input id=i><button id=b>Go</button></form>");
        defer page.close();
        try typeKey(page, "x");
        try page.run("events.length = 0; cancelEnter();");
        try press(page, enter);
        try expectScript(page, "events.join(',')",
            \\keydown:"x",keypress:"x",beforeinput(insertLineBreak,null,true):"x",keyup:"x"
        );
        // The edit is still the user's: leaving the field commits it.
        try page.run("events.length = 0; document.getElementById('i').blur();");
        try expectScript(page, "events.join(',')",
            \\change:"x",blur:"x"
        );
    }
    // With no form, the same: no change until the blur.
    {
        const page = try openWith("<input id=i>");
        defer page.close();
        try typeKey(page, "x");
        try page.run("events.length = 0; cancelEnter();");
        try press(page, enter);
        try page.run("document.getElementById('i').blur();");
        try expectScript(page, "events.join(',')",
            \\keydown:"x",keypress:"x",beforeinput(insertLineBreak,null,true):"x",keyup:"x",change:"x",blur:"x"
        );
    }
}

test "a canceled beforeinput insertLineBreak cancels Enter in a text field: no change, no implicit submission" {
    try helpers.onFreshThread(canceledBeforeInputCancelsEnter);
}

fn readonlyFieldFiresNoBeforeInput() !void {
    // A readonly field is no editing host: no beforeinput, and Enter still
    // submits its form (Chrome: InsertNewline is not enabled there, so the
    // keypress reaches the implicit submission; Firefox: the read-only
    // editor dispatches nothing).
    const page = try openWith("<form id=f><input id=i readonly value=r></form>");
    defer page.close();
    try page.run("events.length = 0;");
    try press(page, enter);
    try expectScript(page, "events.join(',')",
        \\keydown:"r",keypress:"r",submit:"r",keyup:"r"
    );
}

test "a readonly text field fires no beforeinput on Enter and still submits" {
    try helpers.onFreshThread(readonlyFieldFiresNoBeforeInput);
}

fn textareaEnterIsALineBreak() !void {
    // A textarea's Enter (GitHub #581): beforeinput and input
    // insertLineBreak, data null, and a line break; no commit.
    {
        const page = try openWith("<form id=f><textarea id=i></textarea></form>");
        defer page.close();
        try typeThenEnter(page, "x");
        try expectScript(page, "events.join(',')",
            \\keydown:"x",keypress:"x",beforeinput(insertLineBreak,null,true):"x",input(insertLineBreak,null,false):"x\n",keyup:"x\n"
        );
    }
    // Canceled: no line break, no input.
    {
        const page = try openWith("<textarea id=i></textarea>");
        defer page.close();
        try typeKey(page, "x");
        try page.run("events.length = 0; cancelEnter();");
        try press(page, enter);
        try expectScript(page, "events.join(',')",
            \\keydown:"x",keypress:"x",beforeinput(insertLineBreak,null,true):"x",keyup:"x"
        );
    }
}

test "a textarea's Enter stays beforeinput and input insertLineBreak and a line break, and canceling it inserts nothing" {
    try helpers.onFreshThread(textareaEnterIsALineBreak);
}
