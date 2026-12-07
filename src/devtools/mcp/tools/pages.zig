//! The navigation tools: list_pages, select_page, close_page, new_page,
//! navigate_page - chrome-devtools-mcp's src/tools/pages.ts
//! (chrome-devtools-mcp-v1.13.0), with Puppeteer's page operations as the
//! CDP commands they send: goto is Page.navigate then the load event
//! (Puppeteer's default waitUntil 'load'), reload Page.reload, a new page
//! Target.createTarget(about:blank) then goto, close Target.closeTarget.

const std = @import("std");
const registry = @import("../tools.zig");
const Context = registry.Context;
const Tool = registry.Tool;
const session_mod = @import("../session.zig");
const Session = session_mod.Session;
const Page = session_mod.Page;
const Response = @import("../response.zig").Response;
const client_mod = @import("../client.zig");
const Deadline = client_mod.Deadline;
const wait = @import("../wait.zig");
const url_check = @import("../url_check.zig");

pub const list = [_]Tool{
    .{ .name = "close_page", .page_tool = false, .run = closePage },
    .{ .name = "handle_dialog", .page_tool = true, .run = handleDialog },
    .{ .name = "list_pages", .page_tool = false, .run = listPages },
    .{ .name = "navigate_page", .page_tool = true, .run = navigatePage },
    .{ .name = "new_page", .page_tool = false, .run = newPage },
    .{ .name = "resize_page", .page_tool = true, .run = resizePage },
    .{ .name = "select_page", .page_tool = false, .run = selectPage },
};

/// McpContext's CLOSE_PAGE_ERROR.
const close_page_error = "The last open page cannot be closed. It is fine to keep it open.";
/// McpPage's NAVIGATION_TIMEOUT: the pages' default navigation timeout
/// (Page.setDefaultNavigationTimeout).
const default_navigation_timeout_ms: u32 = 10_000;

/// resize_page (src/tools/pages.ts resizePage): the page's window back to
/// its normal state when it is not (Browser.getWindowBounds, then
/// setWindowBounds - twice from fullscreen, "on Ubuntu"; any failure there
/// ignored: "Window APIs are not supported on all platforms"), then
/// Puppeteer's page.resize - Browser.setContentsSize of the page's window
/// (Browser.getWindowForTarget on the page's session); the answer is the
/// pages.
fn resizePage(ctx: *Context, args: std.json.ObjectMap, page: ?*Page, response: *Response) anyerror!void {
    const target = page.?;
    // The schema made both positive integers.
    const width: i64 = @intFromFloat(registry.numberArg(args, "width") orelse 0);
    const height: i64 = @intFromFloat(registry.numberArg(args, "height") orelse 0);
    const window_id = windowIdOf(ctx, target) catch |err| switch (err) {
        error.OutOfMemory => return err,
        else => null,
    };
    if (window_id) |id| restoreWindow(ctx, id) catch |err| if (err == error.OutOfMemory) return err;
    // page.resize: its own windowId(), whose failure is the tool's.
    const id = windowIdOf(ctx, target) catch |err| switch (err) {
        error.OutOfMemory => return err,
        error.ToolFailed => return err,
        else => return ctx.fail("Protocol error (Browser.getWindowForTarget): {t}", .{err}),
    };
    const params = try std.fmt.allocPrint(ctx.arena, "{{\"windowId\":{d},\"width\":{d},\"height\":{d}}}", .{ id, width, height });
    var r = try ctx.session.client.call("Browser.setContentsSize", params, target.session_id, session_mod.command_timeout_ms);
    defer r.deinit();
    if (r.errorMessage()) |message| return ctx.fail("Protocol error (Browser.setContentsSize): {s}", .{message});
    response.include_pages = true;
}

/// Puppeteer's page.windowId(): Browser.getWindowForTarget on the page's
/// session.
fn windowIdOf(ctx: *Context, page: *Page) !i64 {
    var r = try ctx.session.client.call("Browser.getWindowForTarget", "{}", page.session_id, session_mod.command_timeout_ms);
    defer r.deinit();
    if (r.errorMessage()) |message| return ctx.fail("Protocol error (Browser.getWindowForTarget): {s}", .{message});
    const id = (r.result() orelse return error.NoResult).object.get("windowId") orelse return error.NoResult;
    if (id != .integer) return error.NoResult;
    return id.integer;
}

/// resizePage's restore: Browser.getWindowBounds, then setWindowBounds to
/// "normal" - twice for fullscreen - when the window is not normal.
fn restoreWindow(ctx: *Context, window_id: i64) !void {
    const params = try std.fmt.allocPrint(ctx.arena, "{{\"windowId\":{d}}}", .{window_id});
    var r = try ctx.session.client.call("Browser.getWindowBounds", params, "", session_mod.command_timeout_ms);
    defer r.deinit();
    if (r.errorMessage() != null) return error.ProtocolError;
    const bounds = (r.result() orelse return error.ProtocolError).object.get("bounds") orelse return error.ProtocolError;
    const state = session_mod.str(bounds.object.get("windowState"));
    if (std.mem.eql(u8, state, "normal")) return;
    const restore = try std.fmt.allocPrint(ctx.arena, "{{\"windowId\":{d},\"bounds\":{{\"windowState\":\"normal\"}}}}", .{window_id});
    const times: usize = if (std.mem.eql(u8, state, "fullscreen")) 2 else 1;
    for (0..times) |_| {
        var s = try ctx.session.client.call("Browser.setWindowBounds", restore, "", session_mod.command_timeout_ms);
        s.deinit();
    }
}

fn listPages(ctx: *Context, args: std.json.ObjectMap, page: ?*Page, response: *Response) anyerror!void {
    _ = .{ ctx, args, page };
    response.include_pages = true;
    // src/tools/pages.ts: response.setListThirdPartyDeveloperTools().
    response.list_third_party_tools = true;
}

fn selectPage(ctx: *Context, args: std.json.ObjectMap, page: ?*Page, response: *Response) anyerror!void {
    _ = page;
    const id = registry.numberArg(args, "pageId") orelse return ctx.fail("Input validation error: Invalid arguments for tool select_page: pageId: Invalid input: expected number, received undefined", .{});
    const target = ctx.session.pageById(@intFromFloat(id)) orelse return ctx.fail("No page found", .{});
    try emulateFocus(ctx, target);
    ctx.session.select(target);
    response.include_pages = true;
    // src/tools/pages.ts: response.setListThirdPartyDeveloperTools().
    response.list_third_party_tools = true;
    response.page = target;
    if (registry.boolArg(args, "bringToFront") orelse false) try command(ctx, target, "Page.bringToFront", "{}");
}

fn closePage(ctx: *Context, args: std.json.ObjectMap, page: ?*Page, response: *Response) anyerror!void {
    _ = page;
    const id = registry.numberArg(args, "pageId") orelse return ctx.fail("Input validation error: Invalid arguments for tool close_page: pageId: Invalid input: expected number, received undefined", .{});
    const target = ctx.session.pageById(@intFromFloat(id)) orelse return ctx.fail("No page found", .{});
    const live = try ctx.session.livePages(ctx.arena);
    if (live.len == 1) {
        try response.line("{s}", .{close_page_error});
    } else {
        const params = try std.fmt.allocPrint(ctx.arena, "{{\"targetId\":{f}}}", .{std.json.fmt(target.target_id, .{})});
        var r = try ctx.session.client.call("Target.closeTarget", params, "", session_mod.command_timeout_ms);
        defer r.deinit();
        if (r.errorMessage()) |message| return ctx.fail("{s}", .{message});
        target.closed = true;
    }
    response.include_pages = true;
    // src/tools/pages.ts: response.setListThirdPartyDeveloperTools().
    response.list_third_party_tools = true;
}

fn newPage(ctx: *Context, args: std.json.ObjectMap, page: ?*Page, response: *Response) anyerror!void {
    _ = page;
    const url = registry.stringArg(args, "url") orelse return ctx.fail("Input validation error: Invalid arguments for tool new_page: url: Invalid input: expected string, received undefined", .{});
    if (try url_check.validate(ctx.arena, url, ctx.url_options)) |message| return ctx.fail("{s}", .{message});
    const background = registry.boolArg(args, "background") orelse false;
    const session = ctx.session;
    const previous = session.selected;
    var context_id: ?[]const u8 = null;
    var context_name: ?[]const u8 = null;
    if (registry.stringArg(args, "isolatedContext")) |name| {
        context_name = name;
        if (session.isolated_contexts.get(name)) |existing| {
            context_id = existing;
        } else {
            var created = try session.client.call("Target.createBrowserContext", "{}", "", session_mod.command_timeout_ms);
            defer created.deinit();
            if (created.errorMessage()) |message| return ctx.fail("Protocol error (Target.createBrowserContext): {s}", .{message});
            const id = session_mod.str(created.result().?.object.get("browserContextId"));
            const key = try session.allocator.dupe(u8, name);
            errdefer session.allocator.free(key);
            const value = try session.allocator.dupe(u8, id);
            errdefer session.allocator.free(value);
            try session.isolated_contexts.put(session.allocator, key, value);
            context_id = value;
        }
    }
    var params: std.Io.Writer.Allocating = .init(ctx.arena);
    try params.writer.writeAll("{\"url\":\"about:blank\"");
    if (context_id) |id| try params.writer.print(",\"browserContextId\":{f}", .{std.json.fmt(id, .{})});
    if (background) try params.writer.writeAll(",\"background\":true");
    try params.writer.writeAll("}");
    var created = try session.client.call("Target.createTarget", params.written(), "", session_mod.command_timeout_ms);
    defer created.deinit();
    if (created.errorMessage()) |message| return ctx.fail("Protocol error (Target.createTarget): {s}", .{message});
    const target_id = session_mod.str(created.result().?.object.get("targetId"));
    // The auto-attach announces it (Puppeteer waits for the page's target).
    const Waiter = struct {
        session: *Session,
        target_id: []const u8,
        fn found(self: @This()) bool {
            return self.session.pageByTarget(self.target_id) != null;
        }
    };
    if (!try session.waitUntil(session.new_page_attach_ms, Waiter{ .session = session, .target_id = target_id }, Waiter.found)) {
        // Puppeteer's newPage throws here and leaves the target it asked
        // for (waitForTarget's TimeoutError) - in Chrome the target exists
        // and attaches at once, so this never leaves a tab behind. Crane
        // makes the tab on its context's thread, which a page's script may
        // hold past the wait (GH #130): the tab would then appear later, in
        // no list the caller was told of, and run unwatched (GH #138). So
        // the target goes: Target.closeTarget cancels a tab not made yet
        // (browser_target.zig closeTarget, cancelPendingTab), as this tool's
        // navigation failure below closes the page it made.
        const close_params = try std.fmt.allocPrint(ctx.arena, "{{\"targetId\":{f}}}", .{std.json.fmt(target_id, .{})});
        if (session.client.call("Target.closeTarget", close_params, "", session_mod.command_timeout_ms)) |r| {
            var closed = r;
            closed.deinit();
        } else |_| {}
        return ctx.fail("Timed out waiting for the new page", .{});
    }
    try session.initPages();
    const new = session.pageByTarget(target_id).?;
    if (context_name) |name| new.isolated_context = try session.allocator.dupe(u8, name);
    try emulateFocus(ctx, new);
    session.select(new);
    session.snapshot();
    response.page = new;
    const timeout = timeoutArg(args);
    const Goto = struct {
        page: *Page,
        url: []const u8,
        timeout: ?u32,
        pub fn run(self: @This(), c: *Context) !void {
            try goto(c, self.page, self.url, self.timeout orelse default_navigation_timeout_ms);
        }
    };
    _ = wait.afterAction(ctx, new, .{ .timeout = timeout }, Goto{ .page = new, .url = url, .timeout = timeout }) catch |err| {
        if (err != error.ToolFailed) return err;
        // A dialog-blocked load stays open for handle_dialog (the pages are
        // listed); otherwise the previous selection comes back and the new
        // tab is closed.
        if (new.dialog != null) response.include_pages = true;
        if (new.dialog == null) {
            if (previous) |p| if (!p.closed) session.select(p);
            if ((try session.livePages(ctx.arena)).len > 1) {
                const close_params = try std.fmt.allocPrint(ctx.arena, "{{\"targetId\":{f}}}", .{std.json.fmt(new.target_id, .{})});
                if (session.client.call("Target.closeTarget", close_params, "", session_mod.command_timeout_ms)) |r| {
                    var closed = r;
                    closed.deinit();
                    new.closed = true;
                } else |_| {}
            }
        }
        return err;
    };
    response.include_pages = true;
    // src/tools/pages.ts: response.setListThirdPartyDeveloperTools().
    response.list_third_party_tools = true;
}

/// handle_dialog: Dialog.accept(promptText) / dismiss() - awaited; an
/// answer that fails (the dialog already closed) is not an error.
fn handleDialog(ctx: *Context, args: std.json.ObjectMap, page: ?*Page, response: *Response) anyerror!void {
    const target = page.?;
    const action = registry.stringArg(args, "action") orelse return ctx.fail("Input validation error: Invalid arguments for tool handle_dialog: action: Invalid option: expected one of \"accept\"|\"dismiss\"", .{});
    if (target.dialog == null) return ctx.fail("No open dialog found", .{});
    const accept = std.mem.eql(u8, action, "accept");
    var params: std.Io.Writer.Allocating = .init(ctx.arena);
    try params.writer.print("{{\"accept\":{}", .{accept});
    if (accept) if (registry.stringArg(args, "promptText")) |text| try params.writer.print(",\"promptText\":{f}", .{std.json.fmt(text, .{})});
    try params.writer.writeAll("}");
    if (ctx.session.client.call("Page.handleJavaScriptDialog", params.written(), target.session_id, session_mod.command_timeout_ms)) |r| {
        var answered = r;
        answered.deinit();
    } else |err| if (err == error.OutOfMemory) return err;
    try response.line("Successfully {s} the dialog", .{if (accept) "accepted" else "dismissed"});
    target.clearDialog(ctx.session.allocator);
    response.include_pages = true;
}

/// McpPage.init({emulateFocus: true}): focused-page emulation, asked once
/// per page; a failure is retried by the next page tool.
pub fn emulateFocus(ctx: *Context, page: *Page) !void {
    if (page.focus_emulated) return;
    page.focus_emulated = true;
    var r = ctx.session.client.call("Emulation.setFocusEmulationEnabled", "{\"enabled\":true}", page.session_id, session_mod.command_timeout_ms) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        else => {
            page.focus_emulated = false;
            return;
        },
    };
    defer r.deinit();
    if (r.errorMessage() != null) page.focus_emulated = false;
}

/// navigate_page (src/tools/pages.ts navigatePage). On a page whose load
/// never completes it replies after about TWICE its timeout, as the
/// reference does: goto rejects at the timeout (one deadline, `goto`), and
/// then WaitForHelper.waitForEventsAfterAction waits again, up to the same
/// timeout, for the navigation it saw start - a timer it starts after the
/// action (wait.zig afterAction) - and then for a stable DOM. new_page has
/// no second wait: goto's rejection ends its action, so it replies after
/// the timeout. Measured against chrome-devtools-mcp 1.13.0 and Chrome for
/// Testing 157 with a 3000 ms timeout (GH #120; tmp/probes/cdp2/probe120.mjs):
/// navigate_page 6105-6114 ms (9005-9010 ms when the stable-DOM evaluation
/// itself times out), new_page 3048-3539 ms.
fn navigatePage(ctx: *Context, args: std.json.ObjectMap, page: ?*Page, response: *Response) anyerror!void {
    const target = page.?;
    const url = registry.stringArg(args, "url");
    var kind = registry.stringArg(args, "type");
    if (kind == null and url == null) return ctx.fail("Either URL or a type is required.", .{});
    if (kind == null) kind = "url";
    if (url) |u| if (try url_check.validate(ctx.arena, u, ctx.url_options)) |message| return ctx.fail("{s}", .{message});
    const timeout = timeoutArg(args);
    var init_script_id: ?[]const u8 = null;
    if (registry.stringArg(args, "initScript")) |source| {
        const params = try std.fmt.allocPrint(ctx.arena, "{{\"source\":{f}}}", .{std.json.fmt(source, .{})});
        var r = try ctx.session.client.call("Page.addScriptToEvaluateOnNewDocument", params, target.session_id, session_mod.command_timeout_ms);
        defer r.deinit();
        if (r.errorMessage()) |message| return ctx.fail("Protocol error (Page.addScriptToEvaluateOnNewDocument): {s}", .{message});
        if (r.result()) |result| init_script_id = try ctx.arena.dupe(u8, session_mod.str(result.object.get("identifier")));
    }
    defer if (init_script_id) |id| {
        const params = std.fmt.allocPrint(ctx.arena, "{{\"identifier\":{f}}}", .{std.json.fmt(id, .{})}) catch null;
        if (params) |p| {
            if (ctx.session.client.call("Page.removeScriptToEvaluateOnNewDocument", p, target.session_id, session_mod.command_timeout_ms)) |r| {
                var owned = r;
                owned.deinit();
            } else |_| {}
        }
    };
    const action = registry.stringArg(args, "handleBeforeUnload") orelse "accept";
    const Navigate = struct {
        page: *Page,
        kind: []const u8,
        url: ?[]const u8,
        timeout: ?u32,
        ignore_cache: bool,
        response: *Response,

        pub fn run(self: @This(), c: *Context) !void {
            const t = self.timeout orelse session_mod.Emulation.defaultNavigationTimeoutMs(self.page.emulation.network_conditions, self.page.emulation.cpu_throttling_rate);
            if (std.mem.eql(u8, self.kind, "url")) {
                const to = self.url orelse return c.fail("A URL is required for navigation of type=url.", .{});
                if (goto(c, self.page, to, t)) {
                    try self.response.line("Successfully navigated to {s}.", .{to});
                } else |err| {
                    if (err != error.ToolFailed) return err;
                    try self.response.line("Unable to navigate in the selected page: {s}.", .{c.failure.?});
                    c.failure = null;
                }
            } else if (std.mem.eql(u8, self.kind, "reload")) {
                if (reload(c, self.page, self.ignore_cache, t)) {
                    try self.response.line("Successfully reloaded the page.", .{});
                } else |err| {
                    if (err != error.ToolFailed) return err;
                    try self.response.line("Unable to reload the selected page: {s}.", .{c.failure.?});
                    c.failure = null;
                }
            } else {
                const back = std.mem.eql(u8, self.kind, "back");
                if (history(c, self.page, back, t)) {
                    try self.response.line("Successfully navigated {s} to {s}.", .{ if (back) "back" else "forward", self.page.url });
                } else |err| {
                    if (err != error.ToolFailed) return err;
                    try self.response.line("Unable to navigate {s} in the selected page: {s}.", .{ if (back) "back" else "forward", c.failure.? });
                    c.failure = null;
                }
            }
        }
    };
    const result = try wait.afterAction(ctx, target, .{ .timeout = timeout, .dialog_action = .{ .beforeunload = action } }, Navigate{
        .page = target,
        .kind = kind.?,
        .url = url,
        .timeout = timeout,
        .ignore_cache = registry.boolArg(args, "ignoreCache") orelse false,
        .response = response,
    });
    if (result.dialog_handled) {
        try response.line("{s} a beforeunload dialog.", .{if (std.mem.eql(u8, action, "dismiss")) "Dismissed" else "Accepted"});
        target.clearDialog(ctx.session.allocator);
    }
    response.include_pages = true;
    // src/tools/pages.ts: response.setListThirdPartyDeveloperTools().
    response.list_third_party_tools = true;
}

/// timeoutSchema: 0 or less means the default (null).
fn timeoutArg(args: std.json.ObjectMap) ?u32 {
    const t = registry.numberArg(args, "timeout") orelse return null;
    if (t <= 0) return null;
    return @intFromFloat(@min(t, 3_600_000));
}

/// A command on `page`'s session; its error fails the tool.
fn command(ctx: *Context, page: *Page, method: []const u8, params: []const u8) !void {
    var r = try ctx.session.client.call(method, params, page.session_id, session_mod.command_timeout_ms);
    defer r.deinit();
    if (r.errorMessage()) |message| return ctx.fail("Protocol error ({s}): {s}", .{ method, message });
}

/// Puppeteer's page.goto(url, {timeout}): Page.navigate, then the load
/// event, under ONE deadline started before Page.navigate (its
/// LifecycleWatcher's timeout, which the navigation's answer and the load
/// race): past it, "Navigation timeout of <timeout> ms exceeded"; a
/// navigation error is "<errorText> at <url>".
fn goto(ctx: *Context, page: *Page, url: []const u8, timeout: u32) !void {
    // Puppeteer's Frame.goto, first: `if (!this.page()._isUrlAllowed(url))
    // throw new Error(`Navigation to ${url} is blocked by blocklist/allowlist
    // rules`)` (out/Default/gen/src/third_party/index.js:68681,
    // TargetManager.isUrlAllowed; --blockedUrlPattern / --allowedUrlPattern).
    if (!try ctx.session.url_policy.isUrlAllowed(ctx.arena, url)) return ctx.fail("Navigation to {s} is blocked by blocklist/allowlist rules", .{url});
    const deadline = Deadline.after(timeout);
    page.load_fired = false;
    const params = try std.fmt.allocPrint(ctx.arena, "{{\"url\":{f}}}", .{std.json.fmt(url, .{})});
    var r = ctx.session.client.call("Page.navigate", params, page.session_id, deadline.leftMs()) catch |err| switch (err) {
        error.Timeout => return navigationTimeout(ctx, timeout),
        else => return err,
    };
    defer r.deinit();
    if (r.errorMessage()) |message| return ctx.fail("Protocol error (Page.navigate): {s}", .{message});
    const result = r.result().?.object;
    const error_text = session_mod.str(result.get("errorText"));
    if (error_text.len != 0) return ctx.fail("{s} at {s}", .{ error_text, url });
    // A same-document navigation (no loaderId) has no load to wait for.
    if (result.get("loaderId") == null) return;
    try waitForLoad(ctx, page, deadline, timeout);
}

/// Puppeteer's page.reload: waitForNavigation({timeout}) beside
/// Page.reload (Promise.all) - one deadline over both.
fn reload(ctx: *Context, page: *Page, ignore_cache: bool, timeout: u32) !void {
    const deadline = Deadline.after(timeout);
    page.load_fired = false;
    const params = if (ignore_cache) "{\"ignoreCache\":true}" else "{}";
    var r = ctx.session.client.call("Page.reload", params, page.session_id, deadline.leftMs()) catch |err| switch (err) {
        error.Timeout => return navigationTimeout(ctx, timeout),
        else => return err,
    };
    defer r.deinit();
    if (r.errorMessage()) |message| return ctx.fail("Protocol error (Page.reload): {s}", .{message});
    try waitForLoad(ctx, page, deadline, timeout);
}

/// Puppeteer's goBack/goForward: Page.getNavigationHistory, then
/// Page.navigateToHistoryEntry and its navigation (waitForNavigation: the
/// load of a new document, or a same-document navigation) under one
/// deadline (Promise.all of the two).
fn history(ctx: *Context, page: *Page, back: bool, timeout: u32) !void {
    var h = try ctx.session.client.call("Page.getNavigationHistory", "{}", page.session_id, timeout);
    defer h.deinit();
    if (h.errorMessage()) |message| return ctx.fail("Protocol error (Page.getNavigationHistory): {s}", .{message});
    const result = h.result().?.object;
    const index: i64 = result.get("currentIndex").?.integer;
    const entries = result.get("entries").?.array.items;
    const next = if (back) index - 1 else index + 1;
    if (next < 0 or next >= entries.len) return ctx.fail("History entry to navigate to not found.", .{});
    const entry_id = entries[@intCast(next)].object.get("id").?.integer;
    const deadline = Deadline.after(timeout);
    page.load_fired = false;
    page.same_document_navigated = false;
    const params = try std.fmt.allocPrint(ctx.arena, "{{\"entryId\":{d}}}", .{entry_id});
    var r = ctx.session.client.call("Page.navigateToHistoryEntry", params, page.session_id, deadline.leftMs()) catch |err| switch (err) {
        error.Timeout => return navigationTimeout(ctx, timeout),
        else => return err,
    };
    defer r.deinit();
    if (r.errorMessage()) |message| return ctx.fail("Protocol error (Page.navigateToHistoryEntry): {s}", .{message});
    try waitForNavigation(ctx, page, deadline, timeout);
}

/// LifecycleWatcher's timeout error.
fn navigationTimeout(ctx: *Context, timeout: u32) error{ToolFailed} {
    return ctx.fail("Navigation timeout of {d} ms exceeded", .{timeout});
}

/// Puppeteer's waitForNavigation (LifecycleWatcher, waitUntil "load"): a
/// same-document navigation of the main frame, or a new document's load.
fn waitForNavigation(ctx: *Context, page: *Page, deadline: Deadline, timeout: u32) !void {
    const Navigated = struct {
        page: *Page,
        fn done(self: @This()) bool {
            return self.page.same_document_navigated or self.page.load_fired or self.page.closed;
        }
    };
    if (!try ctx.session.waitUntil(deadline.leftMs(), Navigated{ .page = page }, Navigated.done)) return navigationTimeout(ctx, timeout);
}

/// The load event, by `deadline` (the navigation's: `timeout` names it).
fn waitForLoad(ctx: *Context, page: *Page, deadline: Deadline, timeout: u32) !void {
    const Loaded = struct {
        page: *Page,
        fn done(self: @This()) bool {
            // A dialog that blocks the load is waited out, as Puppeteer's
            // LifecycleWatcher does: the navigation times out and the dialog
            // stays for handle_dialog.
            return self.page.load_fired or self.page.closed;
        }
    };
    if (!try ctx.session.waitUntil(deadline.leftMs(), Loaded{ .page = page }, Loaded.done)) return navigationTimeout(ctx, timeout);
}
