//! Lane flk575 (GitHub #516, #581, #575): Enter in a text field, sent the
//! ways automation sends it.
//! - CDP: Input.insertText, then Input.dispatchKeyEvent Enter as Puppeteer
//!   sends it (keyDown with its text "\r", keyUp). An input commits its edit
//!   - change - before the implicit submission, with no form too, and types
//!   nothing; a textarea gets a line break ("insertLineBreak", "\n"). Chrome
//!   does this (Blink HTMLInputElement::DefaultEventHandler; its key binding's
//!   InsertNewline), and so do Gecko and WebKit for the change.
//! - MCP (chrome-devtools-mcp's tools): fill types a short value (Puppeteer's
//!   ElementHandle.type) and press_key Enter commits it; type_text's
//!   submitKey Enter does the same.
//! Crane fired change only at the focus update, and typed Enter's "\r".

const std = @import("std");
const give_up = @import("give_up");
const testing = std.testing;
const browser_mod = @import("browser");
const devtools = @import("devtools");
const cdp = @import("cdp_client.zig");
const Harness = @import("mcp1_harness.zig").Harness;

const BrowserHost = browser_mod.BrowserHost;
const Browser = browser_mod.Browser;
const LeakChecked = @import("root").poisoning.DebugAllocator(.{ .thread_safe = true });

/// A tab of its own host, and a CDP session on it (cdpt_input_network_fetch_test.zig's shape).
const Page = struct {
    host: *BrowserHost,
    tab: Browser.TabId,
    server: *devtools.Server,
    client: *cdp.Client,
    session: []u8,
    allocator: std.mem.Allocator,

    fn open(allocator: std.mem.Allocator, url: []const u8) !Page {
        const host = try BrowserHost.start(allocator, .{});
        errdefer host.stop();
        const tab = try host.createTab(.{});
        const loaded = try host.navigate(allocator, tab, url, .{ .wait = .complete, .timeout_ms = give_up.hostCall(give_up.default_ms) });
        allocator.free(loaded);
        const server = try devtools.Server.start(allocator, .{ .port = 0, .default_host = host });
        errdefer server.stop();
        var path_buffer: [96]u8 = undefined;
        const client = try cdp.Client.openWebSocket(allocator, server.port, try std.fmt.bufPrint(&path_buffer, "/devtools/browser/{s}", .{server.browser_id.slice()}), null);
        errdefer client.close();
        var params_buffer: [128]u8 = undefined;
        const targets = try client.call("Target.getTargets", "{}", "");
        defer targets.deinit();
        const infos = cdp.at(targets.value, "result.targetInfos").?.array.items;
        if (infos.len == 0) return error.NoTarget;
        const page_id = cdp.stringAt(infos[infos.len - 1], "targetId").?;
        const attached = try client.call("Target.attachToTarget", try std.fmt.bufPrint(&params_buffer, "{{\"targetId\":\"{s}\",\"flatten\":true}}", .{page_id}), "");
        defer attached.deinit();
        const session = try allocator.dupe(u8, cdp.stringAt(attached.value, "result.sessionId").?);
        return .{ .host = host, .tab = tab, .server = server, .client = client, .session = session, .allocator = allocator };
    }

    fn close(self: *Page) void {
        self.allocator.free(self.session);
        self.client.close();
        self.server.stop();
        self.host.stop();
    }

    fn evaluate(self: *Page, source: []const u8) ![]u8 {
        const result = try self.host.evaluate(self.allocator, self.tab, source, .{ .await_promise = true }, give_up.hostCall(give_up.default_ms));
        defer result.deinit(self.allocator);
        return self.allocator.dupe(u8, result.json);
    }

    fn command(self: *Page, method: []const u8, params: []const u8) !void {
        const answer = try self.client.call(method, params, self.session);
        defer answer.deinit();
        if (cdp.at(answer.value, "error") != null) return error.CdpCommandFailed;
    }

    /// Enter as Puppeteer's keyboard.press('Enter') sends it.
    fn pressEnter(self: *Page) !void {
        try self.command("Input.dispatchKeyEvent", "{\"type\":\"keyDown\",\"key\":\"Enter\",\"code\":\"Enter\",\"windowsVirtualKeyCode\":13,\"nativeVirtualKeyCode\":13,\"text\":\"\\r\",\"unmodifiedText\":\"\\r\"}");
        try self.command("Input.dispatchKeyEvent", "{\"type\":\"keyUp\",\"key\":\"Enter\",\"code\":\"Enter\",\"windowsVirtualKeyCode\":13,\"nativeVirtualKeyCode\":13}");
    }
};

test "CDP: Input.insertText then Enter commits an input's edit before its form's submission, types nothing, and breaks a textarea's line" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    // Every event with its inputType and its target's id ('*' marks an
    // untrusted one); the form's submission is cancelled.
    var page = try Page.open(gpa.allocator(), "data:text/html,<form id=f><input id=a></form><input id=b><textarea id=t></textarea><script>window.seen=[];for(const type of ['keydown','keypress','beforeinput','input','change','submit','keyup'])document.addEventListener(type,e=>seen.push(e.type+(e.inputType?'('+e.inputType+')':'')+':'+e.target.id+(e.isTrusted?'':'*')),true);document.addEventListener('submit',e=>e.preventDefault())</script>");
    defer page.close();
    const a = gpa.allocator();

    // An input in a form: the commit, then the implicit submission.
    a.free(try page.evaluate("a.focus()"));
    try page.command("Input.insertText", "{\"text\":\"Buy milk\"}");
    try page.pressEnter();
    // An input with no form: the commit, and nothing typed.
    a.free(try page.evaluate("seen.push('|'); b.focus()"));
    try page.command("Input.insertText", "{\"text\":\"Walk\"}");
    try page.pressEnter();
    // A textarea: a line break, no commit (its blur commits).
    a.free(try page.evaluate("seen.push('|'); t.focus()"));
    try page.command("Input.insertText", "{\"text\":\"x\"}");
    try page.pressEnter();

    const result = try page.evaluate("seen.join(',') + ' / ' + [a.value, b.value, JSON.stringify(t.value)].join(' ')");
    defer a.free(result);
    try testing.expectEqualStrings("{\"type\":\"string\",\"value\":\"" ++
        "beforeinput(insertText):a,input(insertText):a,keydown:a,keypress:a,beforeinput(insertLineBreak):a,change:a,submit:f,keyup:a,|," ++
        "beforeinput(insertText):b,input(insertText):b,keydown:b,keypress:b,beforeinput(insertLineBreak):b,change:b,keyup:b,|," ++
        "beforeinput(insertText):t,input(insertText):t,keydown:t,keypress:t,beforeinput(insertLineBreak):t,input(insertLineBreak):t,keyup:t" ++
        " / Buy milk Walk \\\"x\\\\n\\\"\"}", result);
}

/// The uid take_snapshot gives the first line holding `needle`.
fn uidOf(text: []const u8, needle: []const u8) ![]const u8 {
    var lines = std.mem.splitScalar(u8, text, '\n');
    while (lines.next()) |line| {
        if (std.mem.indexOf(u8, line, needle) == null) continue;
        const at = std.mem.indexOf(u8, line, "uid=") orelse return error.NoUid;
        const rest = line[at + "uid=".len ..];
        const end = std.mem.indexOfScalar(u8, rest, ' ') orelse rest.len;
        return rest[0..end];
    }
    return error.NotInSnapshot;
}

test "MCP: fill then press_key Enter, and type_text with submitKey Enter, commit the field before its form's submission" {
    var h: Harness = .{};
    try h.start();
    defer h.stop();
    const a = h.arena.allocator();
    var r = try h.tool("navigate_page", "{\"pageId\":1,\"url\":\"data:text/html,<form><input id=i aria-label=Todo></form><script>window.seen=[];document.addEventListener('change',e=>seen.push('change'+(e.isTrusted?'':'*')+':'+e.target.value),true);document.addEventListener('submit',e=>{seen.push('submit');e.preventDefault()},true)</script>\"}");
    try testing.expect(!r.is_error);
    r = try h.tool("take_snapshot", "{\"pageId\":1}");
    try testing.expect(!r.is_error);
    const uid = try a.dupe(u8, try uidOf(r.text, "textbox \"Todo\""));

    // fill types a short value; Enter commits it, then the form is submitted.
    r = try h.tool("fill", try std.fmt.allocPrint(a, "{{\"pageId\":1,\"uid\":\"{s}\",\"value\":\"Walk the dog\"}}", .{uid}));
    try testing.expectEqualStrings("Successfully filled out the element", r.text);
    r = try h.tool("press_key", "{\"pageId\":1,\"key\":\"Enter\"}");
    try testing.expectEqualStrings("Successfully pressed key: Enter", r.text);
    // type_text's submit key is the same Enter.
    r = try h.tool("type_text", "{\"pageId\":1,\"text\":\"!\",\"submitKey\":\"Enter\"}");
    try testing.expectEqualStrings("Typed text \"! + Enter\"", r.text);
    r = try h.tool("evaluate_script", "{\"pageId\":1,\"function\":\"() => seen.join(',')\"}");
    try testing.expectEqualStrings("Script ran on page and returned:\n```json\n\"change:Walk the dog,submit,change:Walk the dog!,submit\"\n```", r.text);
}
