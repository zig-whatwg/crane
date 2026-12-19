//! Lane bin1 (GitHub #593): Enter in a single-line text field, sent as CDP
//! sends it (Input.dispatchKeyEvent keyDown with its text "\r", as
//! Puppeteer's keyboard.press('Enter') does), fires beforeinput
//! "insertLineBreak" - cancelable, data null - before the commit (change)
//! and the implicit submission, and no input event; a canceled one ends
//! Enter there (no change, no submission; the blur commits the edit), as in
//! Chrome (Blink EditorCommand::Execute). A textarea's Enter stays
//! "insertLineBreak" and a line break. Crane fired no beforeinput in an
//! input.

const std = @import("std");
const give_up = @import("give_up");
const testing = std.testing;
const browser_mod = @import("browser");
const devtools = @import("devtools");
const cdp = @import("cdp_client.zig");

const BrowserHost = browser_mod.BrowserHost;
const Browser = browser_mod.Browser;
const LeakChecked = @import("root").poisoning.DebugAllocator(.{ .thread_safe = true });

/// A tab of its own host, and a CDP session on it
/// (flk575_enter_change_devtools_test.zig's shape).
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

    fn run(self: *Page, source: []const u8) !void {
        self.allocator.free(try self.evaluate(source));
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

test "CDP: Enter in a text field fires beforeinput insertLineBreak before change and the submission; canceled, it ends Enter; a textarea breaks its line" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    // Every event with its target's id, and a beforeinput or input's
    // inputType, data and cancelable flag ('*' marks an untrusted one); the
    // forms' submissions are cancelled. cancelEnter() cancels the next
    // beforeinput.
    var page = try Page.open(gpa.allocator(), "data:text/html,<form id=f><input id=a></form><form id=g><input id=b><button id=go>Go</button></form><textarea id=t></textarea><script>window.seen=[];for(const type of ['keydown','keypress','beforeinput','input','change','click','submit','keyup','blur'])document.addEventListener(type,e=>seen.push(e.type+(e.inputType?'('+e.inputType+','+e.data+','+e.cancelable+')':'')+':'+e.target.id+(e.isTrusted?'':'*')),true);document.addEventListener('submit',e=>e.preventDefault());window.cancelEnter=()=>document.addEventListener('beforeinput',e=>e.preventDefault(),{capture:true,once:true})</script>");
    defer page.close();
    const a = gpa.allocator();

    // An input in a form: beforeinput, the commit, then the implicit
    // submission; no input event.
    try page.run("a.focus()");
    try page.command("Input.insertText", "{\"text\":\"Buy milk\"}");
    try page.run("seen.length = 0");
    try page.pressEnter();
    // A canceled beforeinput in a form with a submit button: Enter ends
    // there - no change, no click, no submit - and the blur commits.
    try page.run("seen.push('|'); b.focus()");
    try page.command("Input.insertText", "{\"text\":\"Walk\"}");
    try page.run("seen.push('|'); cancelEnter()");
    try page.pressEnter();
    try page.run("seen.push('|'); b.blur()");
    // A textarea: a line break.
    try page.run("seen.push('|'); t.focus()");
    try page.command("Input.insertText", "{\"text\":\"x\"}");
    try page.run("seen.push('|')");
    try page.pressEnter();

    const result = try page.evaluate("seen.join(',') + ' / ' + [a.value, b.value, JSON.stringify(t.value)].join(' ')");
    defer a.free(result);
    try testing.expectEqualStrings("{\"type\":\"string\",\"value\":\"" ++
        "keydown:a,keypress:a,beforeinput(insertLineBreak,null,true):a,change:a,submit:f,keyup:a,|," ++
        "blur:a,beforeinput(insertText,Walk,true):b,input(insertText,Walk,false):b,|," ++
        "keydown:b,keypress:b,beforeinput(insertLineBreak,null,true):b,keyup:b,|," ++
        "change:b,blur:b,|," ++
        "beforeinput(insertText,x,true):t,input(insertText,x,false):t,|," ++
        "keydown:t,keypress:t,beforeinput(insertLineBreak,null,true):t,input(insertLineBreak,null,false):t,keyup:t" ++
        " / Buy milk Walk \\\"x\\\\n\\\"\"}", result);
}
