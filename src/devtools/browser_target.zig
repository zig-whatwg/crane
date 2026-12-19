//! The domains the devtools thread serves: Browser and Target for every
//! session, Security for the browser target, Runtime's one command a
//! tab target answers (tmp/plans/cdp-part1-design.md 3.2), and the Memory
//! command Chrome answers in the browser process for a browser or page
//! session (domains/memory.zig).
//!
//! Chromium's browser-side handlers are the model (content/browser/devtools/
//! protocol/target_handler.cc, browser_handler.cc, security_handler.cc;
//! BSD-3): commands are answered from the target registry and the host API,
//! never by reaching into a page. Each function follows dispatch.zig's
//! handler interface; error messages are Chrome's.

const std = @import("std");
const protocol = @import("protocol/root.zig");
const dispatch = @import("dispatch.zig");
const ids = @import("ids.zig");
const targets = @import("targets.zig");
const host_bridge = @import("host_bridge.zig");
const browser_side = @import("browser_side.zig");
const server_mod = @import("server.zig");
const Server = server_mod.Server;
const Session = targets.Session;
const Reply = dispatch.Reply;

const log = std.log.scoped(.devtools);

/// dispatch.zig's handler set for the devtools thread.
pub const Handlers = struct {
    pub const Browser = BrowserDomain;
    pub const Target = TargetDomain;
    pub const Security = SecurityDomain;
    pub const Runtime = RuntimeDomain;
    pub const Memory = @import("domains/memory.zig");
    /// The browser session's Fetch (lane cdp2 F3c2c): a worker's requests
    /// held on the browser target (domains/fetch.zig BrowserHandlers). A
    /// page or tab session's Fetch commands do not come here: only the
    /// browser session's - and every session's Target and Browser commands -
    /// are this set's (server.zig `devtools_side`).
    pub const Fetch = @import("domains/fetch.zig").BrowserHandlers.Fetch;
    /// Storage's cookie commands, on the browser session and - routed here
    /// by server.zig - a page's (domains/storage.zig; GH #229).
    pub const Storage = @import("domains/storage.zig");
};

fn serverOf(session: *Session) *Server {
    return @ptrCast(@alignCast(session.server));
}

/// The target `target_id` names, or the session's own.
fn targetOrOwn(session: *Session, target_id: ?[]const u8) !*targets.Target {
    const server = serverOf(session);
    if (target_id) |id| return server.findTarget(id) orelse session.fail("No target with given id found");
    return session.target orelse session.fail("No target with given id found");
}

// ============================================================================
// Browser
// ============================================================================

const B = protocol.Browser;

pub const BrowserDomain = struct {
    /// Decision D4 (the user, 2026-11-21): Crane's product (server.zig
    /// `product`, its version build.zig.zon's) and Crane's own user agent.
    pub fn getVersion(session: *Session, _: B.getVersion.Params) !B.getVersion.Result {
        const options = &serverOf(session).options;
        return .{
            .protocolVersion = protocol.protocol_version,
            .product = options.product,
            .revision = options.revision,
            .userAgent = options.user_agent,
            .jsVersion = options.js_version,
        };
    }

    /// Answered, then the embedder ends (browser_handler.cc Close: replies,
    /// then closes every window and exits).
    pub fn close(session: *Session, _: B.close.Params, reply: Reply(B.close)) !void {
        reply.ok(.{});
        serverOf(session).requestClose();
    }

    /// Per browser context: what HTML's download steps do with a response
    /// handed to external software. Recorded for the context; `eventsEnabled`
    /// (Browser.downloadWillBegin/downloadProgress) is part 2.
    pub fn setDownloadBehavior(session: *Session, params: B.setDownloadBehavior.Params) !B.setDownloadBehavior.Result {
        const server = serverOf(session);
        const context = server.findContext(params.browserContextId) orelse return session.fail("Failed to find browser context for id");
        if (params.behavior == .allow or params.behavior == .allowAndName) {
            if (params.downloadPath == null) return session.failWithCode(.invalid_params, "downloadPath not provided");
        }
        context.download_behavior = params.behavior;
        if (context.download_path) |p| server.allocator.free(p);
        context.download_path = if (params.downloadPath) |p| try server.allocator.dupe(u8, p) else null;
        return .{};
    }

    /// The target's window (BrowserHandler::GetWindowForTarget): its id, and
    /// its bounds as its tab keeps them (browser.viewport.windowBounds - the
    /// rect and state the platform, Browser.setWindowBounds or moveTo set),
    /// read on the tab's Browser thread.
    pub fn getWindowForTarget(session: *Session, params: B.getWindowForTarget.Params, reply: Reply(B.getWindowForTarget)) !void {
        const target = try targetOrOwn(session, params.targetId);
        // A crashed tab's window as its Browser last had it: Chrome's browser
        // keeps the window (result2-chrome-window.txt; GH #420).
        if (crashedWindow(target)) |window| return reply.ok(.{ .windowId = target.window_id, .bounds = WindowTask.boundsOf(window) });
        try WindowTask.post(target, .{ .get_for_target = reply }, .{});
    }

    pub fn getWindowBounds(session: *Session, params: B.getWindowBounds.Params, reply: Reply(B.getWindowBounds)) !void {
        const target = windowTarget(session, params.windowId) orelse return session.fail("Browser window not found");
        if (crashedWindow(target)) |window| return reply.ok(.{ .bounds = WindowTask.boundsOf(window) });
        try WindowTask.post(target, .{ .get_bounds = reply }, .{});
    }

    /// The tab's window rect and state, as Chrome's
    /// BrowserHandler::SetWindowBounds changes them (browser.viewport
    /// .setWindowBounds: restore, move/resize, minimize/maximize/
    /// fullscreen), on the tab's Browser thread; the viewport follows (a
    /// headless window's rect IS its viewport).
    pub fn setWindowBounds(session: *Session, params: B.setWindowBounds.Params, reply: Reply(B.setWindowBounds)) !void {
        const target = windowTarget(session, params.windowId) orelse return session.fail("Browser window not found");
        const b = params.bounds;
        // browser_handler.cc SetWindowBounds: a state other than normal
        // takes no position or size.
        if (b.windowState) |state| if (state != .normal and (b.left != null or b.top != null or b.width != null or b.height != null)) {
            return session.failWithCode(.invalid_params, "The 'minimized', 'maximized' and 'fullscreen' states cannot be combined with 'left', 'top', 'width' or 'height'");
        };
        try WindowTask.post(target, .{ .set = reply }, .{
            .x = narrow(b.left),
            .y = narrow(b.top),
            .width = narrow(b.width),
            .height = narrow(b.height),
            .state = if (b.windowState) |state| switch (state) {
                .normal => .normal,
                .minimized => .minimized,
                .maximized => .maximized,
                .fullscreen => .fullscreen,
            } else null,
        });
    }

    /// Chrome's BrowserHandler::SetContentsSize
    /// (chrome/browser/devtools/protocol/browser_handler.cc; reproduced):
    /// the window's bounds grown by the difference between the asked
    /// contents size and the current one - a headless window's rect is its
    /// contents - on the tab's Browser thread, its checks in Chrome's order
    /// (the window's state before the arguments).
    pub fn setContentsSize(session: *Session, params: B.setContentsSize.Params, reply: Reply(B.setContentsSize)) !void {
        const target = windowTarget(session, params.windowId) orelse return session.fail("Browser window not found");
        try WindowTask.post(target, .{ .set_contents = .{ .reply = reply, .width = params.width, .height = params.height } }, .{});
    }

    /// The window bounds a crashed tab's Browser last had (GH #420).
    fn crashedWindow(target: *targets.Target) ?WindowTask.viewport.WindowBounds {
        const page = if (target.type == .tab) (target.partner orelse return null) else target;
        if (!page.crashed) return null;
        const kept = page.crash_tab orelse return null;
        return kept.window;
    }

    fn narrow(value: ?i64) ?i32 {
        const v = value orelse return null;
        return @intCast(std.math.clamp(v, std.math.minInt(i32), std.math.maxInt(i32)));
    }

    fn windowTarget(session: *Session, window_id: i64) ?*targets.Target {
        for (serverOf(session).target_list.items) |t| if (t.window_id == window_id and t.type == .page) return t;
        return null;
    }
};

/// Browser thread: a Browser.* window command for a tab - its bounds read,
/// or changed - answered from there.
const WindowTask = struct {
    side: *browser_side.BrowserSide,
    tab: host_bridge.TabId,
    window_id: i64,
    change: viewport.WindowChange,
    reply: Answer,

    const viewport = @import("browser").viewport;

    const Answer = union(enum) {
        get_for_target: Reply(B.getWindowForTarget),
        get_bounds: Reply(B.getWindowBounds),
        set: Reply(B.setWindowBounds),
        set_contents: SetContents,
    };

    const SetContents = struct {
        reply: Reply(B.setContentsSize),
        width: ?i64,
        height: ?i64,
    };

    fn post(target: *targets.Target, reply: Answer, change: viewport.WindowChange) !void {
        const side = target.context.side;
        const task = try side.allocator.create(WindowTask);
        task.* = .{ .side = side.retain(), .tab = target.tab, .window_id = target.window_id, .change = change, .reply = reply };
        // A Browser that is gone - a crashed tab's (GH #420) - drops the
        // task, which answers and frees it: nothing more to answer or undo
        // here (an errdefer freed it a second time, and the dispatcher
        // answered BrowserGone after the drop's answer).
        _ = side.host.post(task, run, drop);
    }

    fn run(context: ?*anyopaque, b: *host_bridge.Browser) void {
        const task: *WindowTask = @ptrCast(@alignCast(context.?));
        // The side is held until here (BrowserSide.retain): the task frees
        // itself, then lets it go.
        const side = task.side;
        defer side.release();
        defer side.allocator.destroy(task);
        switch (task.reply) {
            .get_for_target => |reply| {
                const window = viewport.windowBounds(b.scope, task.tab) orelse return reply.fail(.server_error, "Browser window not found");
                reply.ok(.{ .windowId = task.window_id, .bounds = WindowTask.boundsOf(window) });
            },
            .get_bounds => |reply| {
                const window = viewport.windowBounds(b.scope, task.tab) orelse return reply.fail(.server_error, "Browser window not found");
                reply.ok(.{ .bounds = WindowTask.boundsOf(window) });
            },
            .set => |reply| {
                viewport.setWindowBounds(b.scope, task.tab, task.change) catch |err| return switch (err) {
                    error.NoSuchTab => reply.fail(.server_error, "Browser window not found"),
                    error.NotNormal => reply.fail(.server_error, "To resize minimized/maximized/fullscreen window, restore it to normal state first."),
                };
                reply.ok(.{});
            },
            .set_contents => |c| setContents(b, task.tab, c),
        }
    }

    fn setContents(b: *host_bridge.Browser, tab: host_bridge.TabId, c: SetContents) void {
        const reply = c.reply;
        const window = viewport.windowBounds(b.scope, tab) orelse return reply.fail(.server_error, "Browser window not found");
        if (window.rect.width <= 0 or window.rect.height <= 0) return reply.fail(.server_error, "Active contents not found");
        if (window.state != .normal) return reply.fail(.server_error, "Restore window to normal state before setting content size");
        if (c.width == null and c.height == null) return reply.fail(.invalid_params, "At least one of 'width' or 'height' must be specified");
        if (c.width) |w| if (w <= 0) return reply.fail(.invalid_params, "Contents 'width' must be a positive value");
        if (c.height) |h| if (h <= 0) return reply.fail(.invalid_params, "Contents 'height' must be a positive value");
        // The window's bounds plus the difference: its contents are its rect.
        const width_diff: i64 = if (c.width) |w| w - window.rect.width else 0;
        const height_diff: i64 = if (c.height) |h| h - window.rect.height else 0;
        if (width_diff != 0 or height_diff != 0) {
            viewport.setWindowBounds(b.scope, tab, .{
                .width = BrowserDomain.narrow(window.rect.width + width_diff),
                .height = BrowserDomain.narrow(window.rect.height + height_diff),
            }) catch |err| return switch (err) {
                error.NoSuchTab => reply.fail(.server_error, "Browser window not found"),
                error.NotNormal => reply.fail(.server_error, "Restore window to normal state before setting content size"),
            };
        }
        reply.ok(.{});
    }

    fn drop(context: ?*anyopaque) void {
        const task: *WindowTask = @ptrCast(@alignCast(context.?));
        switch (task.reply) {
            .set_contents => |c| c.reply.fail(.server_error, "Browser window not found"),
            inline else => |reply| reply.fail(.server_error, "Browser window not found"),
        }
        const side = task.side;
        side.allocator.destroy(task);
        side.release();
    }

    fn boundsOf(window: viewport.WindowBounds) B.Bounds {
        return .{
            .left = window.rect.x,
            .top = window.rect.y,
            .width = window.rect.width,
            .height = window.rect.height,
            .windowState = switch (window.state) {
                .normal => .normal,
                .minimized => .minimized,
                .maximized => .maximized,
                .fullscreen => .fullscreen,
            },
        };
    }
};

// ============================================================================
// Target
// ============================================================================

const T = protocol.Target;

pub const TargetDomain = struct {
    /// TargetHandler::SetDiscoverTargets: on, every existing target matching
    /// the filter is announced at once (tab targets first), then every
    /// creation, change and destruction.
    pub fn setDiscoverTargets(session: *Session, params: T.setDiscoverTargets.Params) !T.setDiscoverTargets.Result {
        const server = serverOf(session);
        if (session.discover) |*f| f.deinit(server.allocator);
        session.discover = null;
        if (!params.discover) return .{};
        session.discover = try targets.Filter.fromParams(server.allocator, params.filter);
        for (server.target_list.items) |t| {
            if (session.discover.?.matches(t.type)) session.emit(T.targetCreated, .{ .targetInfo = targets.targetInfo(t) });
        }
        return .{};
    }

    /// TargetHandler::SetAutoAttach. On a browser session: the targets its
    /// filter takes are attached - the existing ones now, not waiting, and
    /// every new one as it comes, waiting when waitForDebuggerOnStart -
    /// shared and service workers among them, never a dedicated worker
    /// (its page's). On a tab session: its page child. On a page session:
    /// its tab's dedicated workers (a tab's frames run in its agent and are
    /// no targets); on a worker session, its nested workers (GH #87).
    pub fn setAutoAttach(session: *Session, params: T.setAutoAttach.Params) !T.setAutoAttach.Result {
        const server = serverOf(session);
        session.auto_attach.filter.deinit(server.allocator);
        session.auto_attach = .{
            .enabled = params.autoAttach,
            .wait_for_debugger = params.waitForDebuggerOnStart,
            .filter = try targets.Filter.fromParams(server.allocator, params.filter),
        };
        // Popups start held while some browser session waits for new
        // targets (every context's Browser hears it); so do the workers
        // the sessions waiting for them auto-attach (worker_relay.zig).
        server.updatePopupHolds();
        server.updateWorkerHolds();
        if (!params.autoAttach) return .{};
        switch (session.kind) {
            .browser => {
                // Existing targets (Chrome reports them not waiting: they
                // have already started).
                var i: usize = 0;
                while (i < server.target_list.items.len) : (i += 1) {
                    const t = server.target_list.items[i];
                    if (!session.auto_attach.filter.matches(t.type)) continue;
                    // A dedicated worker is its page's; a worker whose
                    // script has not started attaches as it starts.
                    if (t.type == .worker) continue;
                    if (t.relay != null and !t.started) continue;
                    if (alreadyAttachedBy(server, session, t)) continue;
                    _ = server.attach(session, t, false) catch continue;
                }
            },
            // The page child is reported NOT waiting: the wait is the tab
            // session's, whose runIfWaitingForDebugger releases the tab
            // (Chrome, vue-e2e protocol log: the tab attachedToTarget
            // waitingForDebugger true, its page child false - lane cdpr's G1).
            .tab => if (session.target) |tab| if (tab.partner) |page| {
                if (session.auto_attach.filter.matches(.page) and !alreadyAttachedBy(server, session, page)) {
                    _ = try server.attach(session, page, false);
                }
            },
            // The workers that run already (not waiting: they have
            // started), as their sessions would have auto-attached them.
            .page, .worker => {
                var i: usize = 0;
                while (i < server.target_list.items.len) : (i += 1) {
                    const t = server.target_list.items[i];
                    // Its dedicated workers; a page's, its origin's service
                    // workers too (Server.pageHasOriginOf).
                    if ((t.type != .worker and t.type != .service_worker) or !t.started) continue;
                    if (!Server.autoAttachesWorker(session, t)) continue;
                    if (alreadyAttachedBy(server, session, t)) continue;
                    _ = server.attach(session, t, false) catch continue;
                }
            },
        }
        return .{};
    }

    fn alreadyAttachedBy(server: *Server, parent: *Session, target: *targets.Target) bool {
        for (server.sessions.items) |s| if (s.parent == parent and s.target == target) return true;
        return false;
    }

    pub fn getTargetInfo(session: *Session, params: T.getTargetInfo.Params) !T.getTargetInfo.Result {
        const server = serverOf(session);
        if (params.targetId == null and session.target == null) {
            // The browser target (TargetHandler::GetTargetInfo with no id
            // on the browser session).
            return .{ .targetInfo = .{
                .targetId = server.browser_id.slice(),
                .type = "browser",
                .title = "",
                .url = "",
                .attached = true,
                .canAccessOpener = false,
            } };
        }
        const target = try targetOrOwn(session, params.targetId);
        return .{ .targetInfo = targets.targetInfo(target) };
    }

    pub fn getTargets(session: *Session, params: T.getTargets.Params) !T.getTargets.Result {
        const server = serverOf(session);
        const arena = session.arena.?;
        var filter = try targets.Filter.fromParams(arena, params.filter);
        var infos: std.ArrayList(T.TargetInfo) = .empty;
        for (server.target_list.items) |t| {
            if (filter.matches(t.type)) try infos.append(arena, targets.targetInfo(t));
        }
        _ = &filter;
        return .{ .targetInfos = infos.items };
    }

    /// TargetHandler::CreateTarget: a host-opened tab in its own browsing
    /// context group (HTML "create a new top-level traversable"), held when
    /// a session will report it waiting, then navigated to `url`. Answered
    /// at once - after its targetCreated and attachedToTarget, as in Chrome -
    /// whatever the Browser's thread is doing: Chrome's browser process
    /// answers while a renderer is busy (~20 ms while another tab loops,
    /// tmp/probes/hungtab/result-chrome-2.txt). The tab's id is reserved
    /// here (its page target's is its main frame's), its targets are made
    /// pending (targets.PendingTab), and the Browser's thread makes the tab
    /// when it gets there (GH #130). Before this, a tab whose script never
    /// returned held every createTarget of its context until the client gave
    /// up, and each tab was made later for nobody.
    pub fn createTarget(session: *Session, params: T.createTarget.Params) !T.createTarget.Result {
        const server = serverOf(session);
        const browser_context = server.findContext(params.browserContextId) orelse return session.fail("Failed to find browser context with id");
        // The renderer it runs on (lane conc1 B2): one of the context's, or
        // a new one (Server.placeTab).
        const context = server.placeTab(browser_context) catch |err| switch (err) {
            error.OutOfMemory => return err,
            else => {
                log.warn("devtools: a renderer could not start: {t}", .{err});
                return session.fail("Failed to open a new tab");
            },
        };
        const url = if (params.url.len == 0) "about:blank" else params.url;
        const tab = host_bridge.reserveTabId();
        CreateTabTask.post(server, context, url, params.background orelse false, server.wouldWait(context), tab, null, .kept) catch |err| switch (err) {
            error.OutOfMemory => return err,
            error.BrowserGone => return session.fail("Failed to open a new tab"),
        };
        server.addTab(context, tab, null, false, true);
        const id = ids.frameId(context.side.token, tab);
        return .{ .targetId = try session.arena.?.dupe(u8, id.slice()) };
    }

    /// Closed without prompting to unload (Chrome: WebContents::ClosePage
    /// ignores beforeunload for DevTools); answered at once, the
    /// targetDestroyed follows.
    pub fn closeTarget(session: *Session, params: T.closeTarget.Params) !T.closeTarget.Result {
        const server = serverOf(session);
        const target = server.findTarget(params.targetId) orelse return session.failWithCode(.invalid_params, "No target with given id found");
        // A worker is no tab (Chrome 157, tmp/probes/cdpworker1/
        // result-chrome-1.txt; ruling cdpworker1-13): a dedicated worker's
        // WorkerDevToolsAgentHost cannot close; a shared or service worker's
        // host ends the worker (SharedWorkerDevToolsAgentHost::Close,
        // ServiceWorkerDevToolsAgentHost::Close).
        if (target.relay) |relay| {
            if (target.type == .worker) return session.failWithCode(.invalid_params, "Specified target doesn't support closing");
            relay.closeWorker();
            return .{ .success = true };
        }
        // A tab not made yet (createTarget while its Browser was busy): it
        // is never reported (GH #130), and its close follows its making on
        // the Browser's thread, in order - so it is closed whatever runs
        // between, a server's stop included (GH #199: posted later, from
        // CreatedTab, it could come after the context's uninstall).
        const page = if (target.type == .tab) (target.partner orelse target) else target;
        // A crashed tab (GH #418): its renderer is gone, so nothing is left
        // to close on a Browser thread - the target goes now, its sessions'
        // detachedFromTarget and the discoverers' targetDestroyed, as Chrome
        // closes a crashed tab's target (tmp/oom418-probe
        // result-chrome-attach.txt: {success: true}, then those events).
        if (page.crashed) {
            server.removeTarget(page, true);
            return .{ .success = true };
        }
        if (page.pending != null) {
            // Read before the cancel: it removes (frees) the target.
            const side = page.context.side;
            const tab = page.tab;
            server.cancelPendingTab(page);
            CloseTabTask.post(side, tab);
            return .{ .success = true };
        }
        // Chrome ends the target's renderer, its running script included:
        // answered at once, its targetDestroyed ~0.5 s later while its
        // script looped (tmp/probes/hungtab/result-chrome-2.txt). Here every
        // tab of a Browser shares its thread, so what the tab holds the
        // thread in goes first - a blocking fetch its sessions' Fetch
        // holds, a dialog open in it, the script it runs now
        // (host_bridge.abortTabScript: its own, never another tab's) - and
        // then it closes (GH #130).
        //
        // The close goes at the Browser loop's next task boundary
        // (BrowserHost.postUrgent): none of the tab's queued tasks or due
        // timers runs ahead of it, as none runs once Chrome has ended the
        // tab's frame. As an ordinary command it waited for the next turn,
        // behind the tab's queued tasks and every due timer of the turn's
        // timer step - 0.75 s for a page of 20 busy intervals, 6 to 13 s on
        // live sites, while every other tab of the Browser waited too (GH
        // #417; tests/devtools/cdp417_closed_tab_timers_test.zig). It is
        // posted before the abort, so the boundary that follows the stopped
        // script finds it.
        const side = target.context.side;
        server.markClosing(target.context, target.tab);
        server.releaseBlockingHolds(target.context, target.tab);
        _ = host_bridge.answerUserPrompt(side.host, target.tab, false, "");
        CloseTabTask.postUrgent(side, target.tab);
        host_bridge.abortTabScript(side.host, target.tab);
        server.watchAbort(target.context, target.tab);
        return .{ .success = true };
    }

    pub fn activateTarget(session: *Session, params: T.activateTarget.Params) !T.activateTarget.Result {
        const server = serverOf(session);
        const target = server.findTarget(params.targetId) orelse return session.failWithCode(.invalid_params, "No target with given id found");
        // A worker is no tab to bring to the front: answered, nothing done
        // (Chrome 157: result-chrome-1.txt).
        if (target.relay != null) return .{};
        ActivateTabTask.post(target.context.side, target.tab);
        return .{};
    }

    /// TargetHandler::AttachToTarget, flat (`flatten` false is the
    /// deprecated sendMessageToTarget mode: refused).
    pub fn attachToTarget(session: *Session, params: T.attachToTarget.Params) !T.attachToTarget.Result {
        const server = serverOf(session);
        if (!(params.flatten orelse false)) return session.fail("Only flatten mode is supported");
        const target = server.findTarget(params.targetId) orelse return session.failWithCode(.invalid_params, "No target with given id found");
        const attached = try server.attach(session, target, false);
        return .{ .sessionId = attached.id.slice() };
    }

    /// A second browser session on this connection (Vitest's `cdp()`).
    pub fn attachToBrowserTarget(session: *Session, _: T.attachToBrowserTarget.Params) !T.attachToBrowserTarget.Result {
        const server = serverOf(session);
        const attached = try server.attachBrowserSession(session);
        return .{ .sessionId = attached.id.slice() };
    }

    pub fn detachFromTarget(session: *Session, params: T.detachFromTarget.Params) !T.detachFromTarget.Result {
        const server = serverOf(session);
        const victim = blk: {
            if (params.sessionId) |id| break :blk server.findSession(session.connection_id, id);
            if (params.targetId) |id| {
                for (server.sessions.items) |s| {
                    if (s.connection_id == session.connection_id and !s.implicit and s.target != null and s.target.?.id.eql(id)) break :blk s;
                }
            }
            break :blk null;
        } orelse return session.fail("No session with given id");
        server.detach(victim, true);
        return .{};
    }

    /// TargetHandler::CreateBrowserContext: a new Browser on its own thread
    /// ("two instances share nothing", docs/instances.md), with the proxy
    /// asked for.
    pub fn createBrowserContext(session: *Session, params: T.createBrowserContext.Params) !T.createBrowserContext.Result {
        const server = serverOf(session);
        var config = server.options.context_config;
        // An off-the-record context: it never opens the user data directory
        // (Chrome: TargetHandler::CreateBrowserContext makes its contexts
        // with DevToolsBrowserContextManager::CreateBrowserContext - an
        // off-the-record Profile of the original, chrome/browser/devtools/
        // devtools_browser_context_manager.cc). The console started with
        // --user-data-dir hands a config whose profile directory the default
        // Browser holds: a second Browser on it failed with ProfileInUse
        // (lane cdpr's G18), and would have shared its state.
        config.profile_dir = null;
        // The context's proxy (TargetHandler::CreateBrowserContext: a
        // net::ProxyConfig whose proxy_rules() parse proxyServer and whose
        // bypass rules parse proxyBypassList - ProxyRules::ParseFromString,
        // ProxyBypassRules::ParseFromString, which skip what they cannot
        // read). The Browser's network context keeps its own copy.
        var rules: ?ProxyRules = null;
        defer if (rules) |*r| r.deinit();
        if (params.proxyServer) |proxy| {
            rules = try ProxyRules.parse(server.allocator, proxy, params.proxyBypassList orelse "");
            config.proxy = .{ .rules = &rules.? };
        }
        // Its renderers share a Profile of its own (lane conc1 B2) - also
        // when it may run only one: the context's web state is its
        // Profile's, which outlives the renderer that ends with its last tab
        // (Server.retireIfUnused, GH #196), as Chrome keeps an off-the-record
        // context's state in its BrowserContext, never in a renderer. The
        // server's reference, let go with the context.
        const limit = host_bridge.RendererPool.limitOf(server.options.renderer_limit);
        // Its testing APIs are the console's (GitHub #601): the Profile's
        // workers serve the context's Browsers, made from the same config.
        const profile: ?*host_bridge.Profile = try host_bridge.Profile.create(server.allocator, .{ .enable_test_utils = config.enable_test_utils });
        var profile_kept = false;
        defer if (!profile_kept) if (profile) |p| p.release();
        config.profile = profile;
        const host = host_bridge.BrowserHost.start(server.allocator, config) catch |err| {
            log.warn("devtools: a browser context could not start: {t}", .{err});
            return session.fail("Failed to create browser context");
        };
        // A new context has no tab until the client makes one (Chrome:
        // TargetHandler::CreateBrowserContext makes an off-the-record profile
        // with no window - Playwright's newContext, then its createTarget):
        // the Browser's own first page closes before the context is known,
        // so no target of it is ever reported (lane tpg: cdpt_targets'
        // Playwright launch read that page's attachedToTarget for the one it
        // created). A Browser lives on with its first page closed (its agent
        // keeps its isolate entered: protocol_agents createAgent).
        const CloseFirstPage = struct {
            fn run(_: ?*anyopaque, b: *host_bridge.Browser) void {
                const first = b.hostTraversableId() orelse return;
                b.closeTab(first, .{}) catch |err| log.warn("devtools: a new context's first page did not close: {t}", .{err});
            }
        };
        host.call(null, CloseFirstPage.run) catch {};
        const context = server.addContext(host, true) catch |err| {
            host.stop();
            return err;
        };
        if (profile) |p| {
            context.profile = p;
            context.profile_owned = true;
            profile_kept = true;
            context.limit = limit;
            // The workers its Profile hosts are this context's targets
            // (lane conc1 B6a-1): its door on the Profile's scope.
            context.door.installOnProfile(p.scope) catch |err| log.warn("devtools: the context's Profile's workers are no targets: {t}", .{err});
        }
        // Its proxy, for its later renderers - and, with one renderer, for
        // the one that replaces it after a crash (GH #420).
        if (params.proxyServer) |proxy| context.proxy_server = try server.allocator.dupe(u8, proxy);
        if (params.proxyBypassList) |bypass| context.proxy_bypass = try server.allocator.dupe(u8, bypass);
        if (params.disposeOnDetach orelse false) context.dispose_with = session.connection_id;
        server.updatePopupHolds();
        return .{ .browserContextId = context.id.slice() };
    }

    pub fn disposeBrowserContext(session: *Session, params: T.disposeBrowserContext.Params) !T.disposeBrowserContext.Result {
        const server = serverOf(session);
        const context = server.findContext(params.browserContextId) orelse return session.fail("Failed to find context with id");
        // The default context's renderer is the server's own once it was
        // revived after a crash (GH #420): asked by identity, not `owned`.
        if (context == server.default_context) return session.fail("Default context cannot be disposed");
        server.disposeContext(context);
        return .{};
    }

    pub fn getBrowserContexts(session: *Session, _: T.getBrowserContexts.Params) !T.getBrowserContexts.Result {
        const server = serverOf(session);
        var list: std.ArrayList([]const u8) = .empty;
        for (server.contexts.items) |c| if (c != server.default_context and !c.disposed and c.primary == null) try list.append(session.arena.?, c.id.slice());
        return .{ .browserContextIds = list.items, .defaultBrowserContextId = server.default_context.?.id.slice() };
    }

    /// Kept for TargetHandler compatibility: remote locations are for
    /// remote targets, which Crane has none of.
    pub fn setRemoteLocations(_: *Session, _: T.setRemoteLocations.Params) !T.setRemoteLocations.Result {
        return .{};
    }

    const ProxyRules = @import("fetch").network.NetworkContext.ProxyRules;
};

// ============================================================================
// Security (the browser target's: every context)
// ============================================================================

const S = protocol.Security;

pub const SecurityDomain = struct {
    /// security_handler.cc SetIgnoreCertificateErrors on the browser
    /// target: every Browser's network context (NetworkContext
    /// accept_insecure_certs) from now on.
    pub fn setIgnoreCertificateErrors(session: *Session, params: S.setIgnoreCertificateErrors.Params) !S.setIgnoreCertificateErrors.Result {
        const server = serverOf(session);
        server.insecure_certs = params.ignore;
        for (server.contexts.items) |c| {
            if (!c.disposed) @import("domains/security.zig").InsecureCertsTask.post(c.side, params.ignore);
        }
        return .{};
    }

    pub fn enable(_: *Session, _: S.enable.Params) !S.enable.Result {
        return .{};
    }

    pub fn disable(_: *Session, _: S.disable.Params) !S.disable.Result {
        return .{};
    }
};

// ============================================================================
// Runtime on a tab target
// ============================================================================

pub const RuntimeDomain = struct {
    /// A tab session was told its target waits for the debugger: this
    /// session is done waiting (the hold goes when every waiting session
    /// has run).
    pub fn runIfWaitingForDebugger(session: *Session, _: protocol.Runtime.runIfWaitingForDebugger.Params) !protocol.Runtime.runIfWaitingForDebugger.Result {
        const server = serverOf(session);
        if (session.waiting) {
            session.waiting = false;
            if (session.target) |t| {
                // A tab target's waiting is its page's.
                const page = if (t.type == .tab) (t.partner orelse t) else t;
                server.doneWaiting(page, session.id);
            }
        }
        return .{};
    }
};

// ============================================================================
// Tasks on the Browser thread
// ============================================================================

/// Devtools thread: post the making of tab `tab` (its id reserved, or a
/// crashed tab's own: GH #420) to `context`'s Browser, as createTarget does.
pub fn makeTab(server: *Server, context: *targets.Context, url: ?[]const u8, background: bool, hold: bool, tab: host_bridge.TabId) error{ OutOfMemory, BrowserGone }!void {
    return CreateTabTask.post(server, context, url orelse "about:blank", background, hold, tab, null, .kept);
}

/// `makeTab` for a crashed tab revived with its saved session history
/// (GH #420 B3): `history` (OWNED, taken - freed here whatever happens) is
/// restored in place of the tab's initial entry, its current entry as
/// `current` says (Browser.CreateTabOptions.restore); the tab waits for
/// what revives it - the reload (browser_side.ReviveReloadTask), or the
/// queued navigation or traversal.
pub fn reviveTab(server: *Server, context: *targets.Context, history: host_bridge.Browser.SavedHistory, current: host_bridge.Browser.RestoreCurrent, tab: host_bridge.TabId) error{ OutOfMemory, BrowserGone }!void {
    return CreateTabTask.post(server, context, "about:blank", false, false, tab, history, current);
}

const CreateTabTask = struct {
    server: *Server,
    side: *browser_side.BrowserSide,
    url: []u8,
    background: bool,
    hold: bool,
    /// The id its tab takes (host_bridge.reserveTabId).
    tab: host_bridge.TabId,
    /// A revived tab's saved session history (OWNED) and what its current
    /// entry keeps (`reviveTab`).
    history: ?host_bridge.Browser.SavedHistory,
    current: host_bridge.Browser.RestoreCurrent,

    fn post(server: *Server, context: *targets.Context, url: []const u8, background: bool, hold: bool, tab: host_bridge.TabId, history: ?host_bridge.Browser.SavedHistory, current: host_bridge.Browser.RestoreCurrent) error{ OutOfMemory, BrowserGone }!void {
        const side = context.side;
        var owned_history = history;
        const task = side.allocator.create(CreateTabTask) catch |err| {
            if (owned_history) |*h| h.deinit(side.allocator);
            return err;
        };
        const copy = side.allocator.dupe(u8, url) catch |err| {
            side.allocator.destroy(task);
            if (owned_history) |*h| h.deinit(side.allocator);
            return err;
        };
        task.* = .{ .server = server, .side = side.retain(), .url = copy, .background = background, .hold = hold, .tab = tab, .history = owned_history, .current = current };
        // Refused, the post has run `drop` - the task freed, the side let
        // go - already: nothing more to undo here. (An errdefer freed the
        // task a second time: createTarget in a context whose one renderer
        // crashed, GH #420's red, a double free.)
        if (!side.host.post(task, run, drop)) return error.BrowserGone;
    }

    fn run(context: ?*anyopaque, b: *host_bridge.Browser) void {
        const task: *CreateTabTask = @ptrCast(@alignCast(context.?));
        const side = task.side;
        defer side.release();
        defer task.free();
        // The context's uninstall ran first - a session message a pause ran
        // ahead of this task, the server's stop (GH #199): the server may be
        // gone, and no remote end will release a hold. The client was
        // answered with the tab's id, so the tab is made as Chrome makes it
        // before answering (TargetHandler::CreateTarget, content/browser/
        // devtools/protocol/target_handler.cc), unheld, and reported to no
        // one.
        const restore: ?*const host_bridge.Browser.SavedHistory = if (task.history) |*h| h else null;
        if (side.uninstalled) {
            _ = host_bridge.createTab(b, .{ .url = task.url, .background = task.background, .reserved_id = task.tab, .restore = restore, .restore_current = task.current, .transition = .auto_toplevel }) catch {};
            return;
        }
        // Its first navigation is an auto_toplevel step, as Chrome's
        // ChromeDevToolsManagerDelegate::CreateNewTarget navigates a new
        // target (NavigateParams(..., ui::PAGE_TRANSITION_AUTO_TOPLEVEL);
        // chrome/browser/devtools/chrome_devtools_manager_delegate.cc,
        // Chromium 5a8465c2f0d8): Chrome 160 lists it so (GH #450).
        const result = host_bridge.createTab(b, .{ .url = task.url, .background = task.background, .hold_first_navigation = task.hold, .reserved_id = task.tab, .restore = restore, .restore_current = task.current, .transition = .auto_toplevel });
        // The tab's host event (tab_created) reached the devtools thread's
        // inbox inside createTab: what follows goes after it.
        _ = task.server.postTask(CreatedTab, .{ .side = side, .tab = task.tab, .made = result catch null });
    }

    fn drop(context: ?*anyopaque) void {
        const task: *CreateTabTask = @ptrCast(@alignCast(context.?));
        // The Browser went first: its targets go with its context.
        const side = task.side;
        task.free();
        side.release();
    }

    fn free(task: *CreateTabTask) void {
        const allocator = task.side.allocator;
        allocator.free(task.url);
        if (task.history) |*h| h.deinit(allocator);
        allocator.destroy(task);
    }
};

/// Devtools thread: the Browser's thread got to a createTarget's tab. Made
/// as reserved, its tab_created came first and its pending target took it
/// (Server.addTab). Cancelled meanwhile (closeTarget), the tab goes
/// unreported: closeTarget's close follows its making. Not made, its
/// pending target goes.
const CreatedTab = struct {
    side: *browser_side.BrowserSide,
    tab: host_bridge.TabId,
    made: ?host_bridge.TabId,

    pub fn run(self: *CreatedTab, server: *Server) void {
        const context = server.contextOfSide(self.side) orelse return;
        // Disposed meanwhile: a context the server made stopped its Browser
        // and freed its host, and the tab went with it (GH #199). The
        // embedder's own Browser runs on after the server's stop: a tab the
        // client closed before it was made is still closed (the task below
        // holds the side it names).
        if (context.disposed and context.owned) return;
        if (server.forgetCancelledTab(context, self.tab)) {
            // closeTarget's close, queued behind the making, closes the tab
            // it reserved; one made under another id (never expected) is
            // closed here.
            if (self.made) |made| if (made != self.tab) CloseTabTask.post(self.side, made);
            // It was the renderer's last: the renderer ends (GH #196) - the
            // close, queued on its thread before the end, runs first.
            server.retireIfUnused(context);
            return;
        }
        if (self.made) |made| if (made == self.tab) return;
        // Not made - or, never expected, made under another id: no tab for
        // the target that was announced.
        if (self.made) |made| CloseTabTask.post(self.side, made);
        if (server.pageTargetOf(context, self.tab)) |target| server.removeTarget(target, true);
    }

    pub fn drop(self: *CreatedTab, _: std.mem.Allocator) void {
        _ = self;
    }
};

const CloseTabTask = struct {
    side: *browser_side.BrowserSide,
    tab: host_bridge.TabId,

    fn post(side: *browser_side.BrowserSide, tab: host_bridge.TabId) void {
        const task = side.allocator.create(CloseTabTask) catch return;
        task.* = .{ .side = side.retain(), .tab = tab };
        _ = side.host.post(task, run, drop);
    }

    /// `post` at the next task boundary (BrowserHost.postUrgent), for a tab
    /// that is made: a tab not made yet is closed behind its making, in
    /// order (`post`).
    fn postUrgent(side: *browser_side.BrowserSide, tab: host_bridge.TabId) void {
        const task = side.allocator.create(CloseTabTask) catch return;
        task.* = .{ .side = side.retain(), .tab = tab };
        _ = side.host.postUrgent(task, run, drop);
    }

    fn run(context: ?*anyopaque, b: *host_bridge.Browser) void {
        const task: *CloseTabTask = @ptrCast(@alignCast(context.?));
        // Freed before the call, its side let go after it: the side may have
        // no other holder by now (BrowserSide.retain; GH #199).
        const side = task.side;
        const tab = task.tab;
        side.allocator.destroy(task);
        defer side.release();
        host_bridge.closeTab(b, tab, false) catch |err| switch (err) {
            // Gone already, or never made (a cancelled createTarget whose
            // making failed): nothing to close.
            error.NoSuchTab => {},
            else => log.warn("devtools: closing tab {d}: {t}", .{ tab, err }),
        };
    }

    fn drop(context: ?*anyopaque) void {
        const task: *CloseTabTask = @ptrCast(@alignCast(context.?));
        const side = task.side;
        side.allocator.destroy(task);
        side.release();
    }
};

const ActivateTabTask = struct {
    side: *browser_side.BrowserSide,
    tab: host_bridge.TabId,

    fn post(side: *browser_side.BrowserSide, tab: host_bridge.TabId) void {
        const task = side.allocator.create(ActivateTabTask) catch return;
        task.* = .{ .side = side.retain(), .tab = tab };
        _ = side.host.post(task, run, drop);
    }

    fn run(context: ?*anyopaque, b: *host_bridge.Browser) void {
        const task: *ActivateTabTask = @ptrCast(@alignCast(context.?));
        // Freed before the call, its side let go after it: the side may have
        // no other holder by now (BrowserSide.retain; GH #199).
        const side = task.side;
        const tab = task.tab;
        side.allocator.destroy(task);
        defer side.release();
        host_bridge.activateTab(b, tab) catch {};
    }

    fn drop(context: ?*anyopaque) void {
        const task: *ActivateTabTask = @ptrCast(@alignCast(context.?));
        const side = task.side;
        side.allocator.destroy(task);
        side.release();
    }
};
