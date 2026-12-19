//! The remote end's server: the devtools thread, its listener and pipe, its
//! connections, and the routing of every message (tmp/plans/cdp-part1-design.md
//! 2.1-2.3).
//!
//! Chromium's DevToolsHttpHandler (content/browser/devtools/
//! devtools_http_handler.cc, BSD-3) runs the HTTP server and its WebSocket
//! connections on a thread of its own and hands each message to the UI
//! thread, where DevToolsSession routes it; DevToolsPipeHandler
//! (devtools_pipe_handler.cc) reads and writes the pipe on two threads of
//! its own. Crane's shape is the same:
//! - the ACCEPTOR thread waits for TCP connections (devtoolsAccept, with no
//!   timeout: the server's stop wakes it, so an idle server makes no
//!   syscalls - Chrome's socket watcher on its IO thread's message loop
//!   wakes only for a connection or a quit);
//! - each connection has a READER thread (HTTP request head, then WebSocket
//!   frames - or the pipe's NUL-delimited messages) and a WRITER thread (its
//!   outbound FIFO, framed for its transport). Both are pumps: they decide
//!   nothing;
//! - the DEVTOOLS thread owns everything else - the HTTP endpoints and their
//!   checks, the target registry, every session, the browser target's
//!   domains (browser_target.zig) - and posts a page session's messages to
//!   its Browser's thread (browser_side.zig).
//! The devtools thread never touches a DOM or an engine.

const std = @import("std");
// Crane's version and commit (build.zig.zon, -Dcrane-git-sha): Browser.getVersion.
const build_options = @import("build_options");
const Allocator = std.mem.Allocator;
const platform = @import("platform");
const invariant = @import("invariant");
const runtime = @import("runtime");
const ids = @import("ids.zig");
const http = @import("http.zig");
const ws = @import("websocket_server.zig");
const json_rpc = @import("json_rpc.zig");
const dispatch = @import("dispatch.zig");
const outbound = @import("outbound.zig");
const targets = @import("targets.zig");
const host_bridge = @import("host_bridge.zig");
const browser_side = @import("browser_side.zig");
const browser_target = @import("browser_target.zig");
const memory_domain = @import("domains/memory.zig");
const storage_domain = @import("domains/storage.zig");
const protocol = @import("protocol/root.zig");
const PageSession = @import("page_session.zig").PageSession;
const fetch_interception = @import("fetch_interception.zig");
const held_commands = @import("held_commands.zig");
const page_domains = @import("domains/page_domains.zig");
const fetch_domain = @import("domains/fetch.zig");
const emulation_domain = @import("domains/emulation.zig");
const network_domain = @import("domains/network.zig");
const worker_relay = @import("worker_relay.zig");
const worker_session = @import("worker_session.zig");
const BrowserSide = browser_side.BrowserSide;

/// The Fetch commands the devtools thread answers (dispatch.zig's handler
/// set: domains/fetch.zig DevtoolsThread).
pub const FetchDevtoolsHandlers = struct {
    pub const Fetch = @import("domains/fetch.zig").DevtoolsThread;
};

/// Every Fetch command of a shared or service worker's session, answered on
/// the devtools thread (domains/fetch.zig WorkerHandlers; lane cdpworker1
/// F3c2a).
const FetchWorkerHandlers = @import("domains/fetch.zig").WorkerHandlers;

/// Runtime.terminateExecution on a page's session, answered on the devtools
/// thread (domains/runtime.zig).
const RuntimeDevtoolsHandlers = struct {
    pub const Runtime = @import("domains/runtime.zig").DevtoolsThread;
};

/// How long a context's uninstall waits on a page's script before stopping
/// it (browser_side.uninstallAndWaitAborting): a Browser the context owns
/// ends with it, so at once; one it does not (the console's own, which runs
/// on after the server's stop) only once its script has held the thread a
/// second (GH #130).
fn stopAbortAfterMs(context: *const targets.Context) u32 {
    return if (context.owned) 0 else 1000;
}
const worker_fetch_observer = @import("worker_fetch_observer.zig");

const log = std.log.scoped(.devtools);

fn futexIo() std.Io {
    return std.Io.Threaded.global_single_threaded.io();
}

/// What the embedder starts a server with. Slices are BORROWED for the
/// server's life.
pub const Options = struct {
    /// --remote-debugging-port: 0 for any free port; null for none.
    port: ?u16 = null,
    /// --remote-debugging-pipe: the inherited descriptors (Chrome's 3 and 4).
    pipe: ?Pipe = null,
    /// --remote-allow-origins: origins whose WebSocket upgrades are served
    /// ("*" for any).
    allowed_origins: []const []const u8 = &.{},
    /// --user-data-dir: where DevToolsActivePort is written (null: nowhere).
    user_data_dir: ?[]const u8 = null,
    /// Browser.getVersion's product and /json/version's Browser: `product`.
    product: []const u8 = product,
    /// Browser.getVersion's and /json/version's user agent: Crane's own.
    user_agent: []const u8 = "",
    /// Browser.getVersion's jsVersion and /json/version's V8-Version; empty:
    /// the engine's own (engine.engineVersion - V8's v8::V8::GetVersion, as
    /// Chrome reports V8_VERSION_STRING), or "" from an engine that names
    /// none.
    js_version: []const u8 = "",
    /// Browser.getVersion's revision: `revision`.
    revision: []const u8 = revision,
    /// The default browser context: the embedder's Browser (BORROWED; the
    /// embedder stops it after the server).
    default_host: *host_bridge.BrowserHost,
    /// What Target.createBrowserContext's Browsers are made with.
    context_config: host_bridge.BrowserConfig = .{},
    /// The default context's Profile, the one `default_host` was made with
    /// (BORROWED): the other renderers of the default context share it. Null
    /// keeps the default context on its one Browser.
    default_profile: ?*host_bridge.Profile = null,
    /// --renderer-process-limit (Chrome's switch, content_switches.cc
    /// kRendererProcessLimit): how many renderers - Browsers on threads of
    /// their own sharing their context's Profile - a context's tabs may run
    /// on. Null: this machine's `RendererPool.defaultCap` (lane conc1 B6b),
    /// so a Target.createBrowserContext context gets a Profile of its own;
    /// 1 keeps every context on one Browser.
    renderer_limit: ?u32 = null,
    /// Browser.close, or the pipe's end: the embedder ends (the console
    /// exits, WebDriver ends its session). Called on the devtools thread.
    on_close: ?Callback = null,

    pub const Pipe = struct {
        read_fd: i32 = 3,
        write_fd: i32 = 4,
    };
};

pub const Callback = struct {
    context: ?*anyopaque,
    run: *const fn (?*anyopaque) void,
};

/// Browser.getVersion's product: "Crane/" and build.zig.zon's version
/// whole, as Chrome's product carries its full version. Decision D4 (the
/// user, 2026-11-21) named Crane's product; the 0.1 release made its
/// version whole ([ruling rel01-2] R1, 2026-12-15).
pub const product = "Crane/" ++ build_options.crane_version;

/// Browser.getVersion's revision: "@" and the commit the build names
/// (-Dcrane-git-sha, the full SHA the release tool passes), as Chrome's
/// names its Chromium commit ("@<sha>"); "" when the build names none.
pub const revision = revisionOf(build_options.crane_git_sha);

/// "@<commit>" for a hex commit, "" for anything else ("unknown", the
/// option's default).
pub fn revisionOf(comptime commit: []const u8) []const u8 {
    if (commit.len < 7) return "";
    for (commit) |c| if (!std.ascii.isHex(c)) return "";
    return "@" ++ commit;
}

/// How long the acceptor waits after a failed accept (out of descriptors)
/// before it tries again.
const accept_retry_ms: u32 = 200;

/// The Chromium revision of the pinned protocol's Chrome (Chrome for
/// Testing 157.0.8103.78, tag commit; specs/devtools-protocol/PIN.md): the
/// DevTools front end /json/list's devtoolsFrontendUrl names
/// (kRemoteUrlPattern's "@<revision>").
pub const frontend_revision = "4b3d0dabb8250b6f152d2d85d79e7706e309d087";

pub const Server = struct {
    /// Thread-safe.
    allocator: Allocator,
    options: Options,
    /// The devtools thread's inbox.
    inbox: *runtime.TaskSink,
    /// The browser target's id: /devtools/browser/<id>.
    browser_id: ids.Token,
    port: u16 = 0,
    listener: ?platform.DevtoolsListener = null,
    /// Ends the acceptor's wait: `stopThreads` wakes it.
    accept_wake: ?platform.DevtoolsWake = null,
    acceptor: ?platform.Thread = null,
    devtools_thread: ?platform.Thread = null,
    stopping: std.atomic.Value(bool) = .init(false),
    /// The pages of every Browser the server made end before anything waits
    /// on them (`endPages`): a shutdown. Any thread sets it; the devtools
    /// thread reads it wherever it is about to wait on a renderer of its own.
    ending_pages: std.atomic.Value(bool) = .init(false),
    /// How many waits for a connection the acceptor began (its test's
    /// measure: an idle server begins one).
    accept_waits: std.atomic.Value(u32) = .init(0),
    /// 1 once Browser.close or the pipe's end asked the embedder to end:
    /// the futex word `waitUntilClosed` waits on.
    closed: std.atomic.Value(u32) = .init(0),
    /// Connection threads still running; `stop` waits for 0.
    live_threads: std.atomic.Value(u32) = .init(0),
    /// 1 once the devtools thread has finished its last task.
    devtools_done: std.atomic.Value(u32) = .init(0),
    token_high: u64,
    /// The browser sessions' Fetch.enable, the server's one interception job
    /// counter and its token source, which a worker's thread also makes its
    /// target id from (fetch_interception.BrowserFetch; lane cdp2 F3c2c). A
    /// reference; each context's WorkerDoor holds one too.
    browser_fetch: *fetch_interception.BrowserFetch,

    // The devtools thread's own state.
    connections: std.ArrayList(*Connection) = .empty,
    contexts: std.ArrayList(*targets.Context) = .empty,
    target_list: std.ArrayList(*targets.Target) = .empty,
    sessions: std.ArrayList(*targets.Session) = .empty,
    next_connection_id: u32 = 1,
    next_window_id: i64 = 1,
    default_context: ?*targets.Context = null,
    /// Tabs reserved for a Target.createTarget whose target was closed before
    /// the tab was made (GH #130): when made, the tab is closed and never
    /// reported (`addTab`, browser_target CreatedTab).
    cancelled_tabs: std.ArrayList(CancelledTab) = .empty,
    /// Page.navigate's waits on its tab's running script (`watchNavigate`).
    navigate_watches: std.ArrayList(NavigateWatch) = .empty,
    /// Aborts asked for a tab, renewed while undecided (`watchAbort`).
    abort_watches: std.ArrayList(AbortWatch) = .empty,
    /// Security.setIgnoreCertificateErrors' last value on the browser
    /// target, which every renderer started later takes too.
    insecure_certs: ?bool = null,
    /// The renderer whose Browser ends now (disposeRenderer of a context the
    /// server made): its targets' own connections hear that it went
    /// (endTargetConnection). Devtools thread.
    ending_renderer: ?*targets.Context = null,
    /// The session whose Target or Browser command the devtools thread is
    /// dispatching now (handleMessage). A detach that ends it during its own
    /// command - Target.closeTarget of its own tab not made yet, Target.
    /// detachFromTarget of itself, Target.disposeBrowserContext of its own
    /// context - frees it after the command's answer, and its connection
    /// ends after that answer too (endTargetConnection): the dispatcher
    /// reads the session once its handler returns, and Chrome answers the
    /// command before Inspector.detached (tmp/probes/cdp417/
    /// result-chrome-1.txt B). Devtools thread.
    running: ?*targets.Session = null,
    /// `running` was detached during its command: destroyed after it.
    running_detached: bool = false,
    /// `running`'s connection ends after its command (endTargetConnection);
    /// true when its renderer went too.
    running_ends_connection: ?bool = null,
    /// `running`'s halves on its Browser's and worker's threads, let go after
    /// its command (releaseSession): each ends the session's link - a never
    /// attached page half at once (PageSession.discard), an attached one on
    /// its thread (DetachTask) - and the command's answer goes out on that
    /// link.
    running_halves: RunningHalves = .{},

    /// The in-process links (`openLocal`) not yet closed, by their
    /// connection's id, under `local_links_lock` (any thread opens and
    /// closes one). A link reads the server when it sends or closes, so the
    /// server must outlive every one: `stop` refuses to free it under an
    /// open link, naming it (GitHub #202) - the MCP server stops first.
    local_links: std.ArrayList(u32) = .empty,
    local_links_lock: std.Io.Mutex = .init,

    /// Start the server: its listener and/or pipe, the devtools thread, and
    /// the default browser context's record on its Browser. OWNED by the
    /// caller until `stop`.
    pub fn start(allocator: Allocator, options: Options) !*Server {
        var random_bytes: [16]u8 = undefined;
        platform.fillRandom(&random_bytes);
        const self = try allocator.create(Server);
        errdefer allocator.destroy(self);
        const token_high = std.mem.readInt(u64, random_bytes[0..8], .big);
        const browser_fetch = try fetch_interception.BrowserFetch.create(allocator, token_high);
        errdefer browser_fetch.release();
        self.* = .{
            .allocator = allocator,
            .options = options,
            .inbox = try runtime.TaskSink.create(allocator),
            .browser_id = ids.Token.of(std.mem.readInt(u64, random_bytes[0..8], .little), std.mem.readInt(u64, random_bytes[8..16], .little)),
            .token_high = token_high,
            .browser_fetch = browser_fetch,
        };
        errdefer self.inbox.release();
        // Browser.getVersion's user agent: the Browser's, Crane's default
        // when the embedder gave none.
        if (self.options.user_agent.len == 0) self.options.user_agent = @import("fetch").internal.user_agent.default_user_agent;
        // The JavaScript engine's version, as the engine reports it.
        if (self.options.js_version.len == 0) self.options.js_version = @import("engine").engineVersion() catch "";

        // The default context: the embedder's Browser, installed before a
        // connection can come, with its tabs announced
        // (browser_side.installAndWait).
        const default_context = try self.addContextWith(options.default_host, false, .wait, null);
        self.default_context = default_context;
        // Its renderers share the Profile the embedder made its Browser with;
        // with none, it keeps that one Browser (lane conc1 B2).
        if (options.default_profile) |profile| {
            default_context.profile = profile;
            default_context.limit = host_bridge.RendererPool.limitOf(options.renderer_limit);
            // The workers its Profile hosts are this context's targets (lane
            // conc1 B6a-1, [ruling conc1-47]): its door on the Profile's
            // scope (WorkerDoor.installOnProfile).
            default_context.door.installOnProfile(profile.scope) catch |err| log.warn("devtools: the default context's Profile's workers are no targets: {t}", .{err});
        }

        if (options.port) |port| {
            const listener = try platform.devtoolsListen(port);
            self.listener = listener;
            self.port = listener.port;
        }
        errdefer if (self.listener) |l| platform.devtoolsCloseListener(l);
        if (self.listener != null) self.accept_wake = try platform.devtoolsWakeNew();
        errdefer if (self.accept_wake) |w| platform.devtoolsWakeClose(w);

        self.devtools_thread = try platform.spawnThread(.{ .name = .from("devtools") }, devtoolsMain, self);
        if (self.listener != null) {
            self.acceptor = platform.spawnThread(.{ .name = .from("devtools-accept") }, acceptorMain, self) catch |err| {
                self.stopThreads();
                return err;
            };
        }
        if (options.pipe) |pipe| {
            const fds = platform.devtoolsOpenInheritedPipe(pipe.read_fd, pipe.write_fd) catch |err| {
                self.stopThreads();
                return err;
            };
            self.openConnection(.{ .pipe = fds }) catch |err| {
                self.stopThreads();
                return err;
            };
        }
        if (options.user_data_dir) |dir| self.writeActivePort(dir);
        return self;
    }

    /// `ws://127.0.0.1:<port>/devtools/browser/<id>`, into `buffer`.
    pub fn browserUrl(self: *const Server, buffer: []u8) []const u8 {
        return std.fmt.bufPrint(buffer, "ws://127.0.0.1:{d}/devtools/browser/{s}", .{ self.port, self.browser_id.slice() }) catch "";
    }

    /// Block until Browser.close, the pipe's end, or `stop`.
    pub fn waitUntilClosed(self: *Server) void {
        while (self.closed.load(.acquire) == 0) {
            futexIo().futexWaitTimeout(u32, &self.closed.raw, 0, .none) catch {};
        }
    }

    /// Whether the server was asked to close (Browser.close, the pipe's end).
    pub fn isClosed(self: *const Server) bool {
        return self.closed.load(.acquire) != 0;
    }

    /// Stop: every connection closes, every session detaches, the Browsers
    /// Target.createBrowserContext made stop; the default Browser keeps
    /// running (it is the embedder's). Frees the server.
    pub fn stop(self: *Server) void {
        // An in-process link still open would read the server after it is
        // freed: its LocalLink.send and .close reach `connection.server`.
        // The embedder's order - the MCP server's link closed first, then the
        // DevTools server stopped (tools/crane.zig, the MCP test harnesses) -
        // is the contract, and breaking it fails here, naming the link,
        // instead of as a use-after-free later (GitHub #202).
        self.refuseStopWithOpenLink();
        // The Browsers the server made end with it, their pages first, as
        // Chrome's renderers are terminated with their browser contexts
        // (`endPages`): StopTask kills each before it waits on it.
        self.ending_pages.store(true, .release);
        self.stopThreads();
        // No worker posts to the inbox from here on - it is released next,
        // and a worker of a Browser the server does not own runs on
        // (ruling cdpworker1-3). StopTask closed them already, unless it
        // never ran.
        for (self.contexts.items) |c| c.door.close();
        self.inbox.close();
        self.inbox.release();
        if (self.listener) |l| platform.devtoolsCloseListener(l);
        if (self.accept_wake) |w| platform.devtoolsWakeClose(w);
        for (self.target_list.items) |t| self.freeTarget(t);
        self.target_list.deinit(self.allocator);
        for (self.sessions.items) |s| self.freeSession(s);
        self.sessions.deinit(self.allocator);
        for (self.contexts.items) |c| self.freeContext(c);
        self.contexts.deinit(self.allocator);
        self.cancelled_tabs.deinit(self.allocator);
        for (self.navigate_watches.items) |w| w.marker.release();
        self.navigate_watches.deinit(self.allocator);
        self.abort_watches.deinit(self.allocator);
        self.connections.deinit(self.allocator);
        // Empty (`refuseStopWithOpenLink`): an openLocal racing the stop was
        // refused by the closed inbox and took itself off.
        self.local_links.deinit(self.allocator);
        // Every browser session ended above (`freeSession`), and every door
        // let go of nothing it still needs: the doors that outlive the server
        // (a worker that runs on) hold their own reference.
        const browser_fetch = self.browser_fetch;
        self.allocator.destroy(self);
        browser_fetch.release();
    }

    /// Any thread: end the pages of every Browser the server made - each
    /// renderer of every context, Target.createBrowserContext's and the
    /// pool's (BrowserHost.endPages: its agent killed, its Browser ended
    /// without a word, every command to it dropped) - as a browser
    /// terminates its renderers at shutdown, never waiting for a page's
    /// script (GH #161). The embedder's own Browser (the default context's
    /// first renderer) is the embedder's to end. Returns at once: the
    /// devtools thread kills them (`EndPagesTask`), and from now on kills a
    /// renderer before it waits on it - a disposal's uninstall, the stop's.
    /// For a shutdown, before the MCP and DevTools servers stop.
    pub fn endPages(self: *Server) void {
        self.ending_pages.store(true, .release);
        _ = self.postTask(EndPagesTask, .{});
    }

    /// The devtools thread: `endPages`'s kills, of every renderer the server
    /// made that is not disposed yet.
    fn endOwnedPages(self: *Server) void {
        for (self.contexts.items) |c| {
            if (c.owned and !c.disposed) c.host.endPages();
        }
    }

    /// The devtools thread, about to wait on `context`'s Browser: during a
    /// shutdown (`ending_pages`), a renderer the server made is killed first,
    /// so that the wait never waits on its page.
    fn endPagesIfEnding(self: *Server, context: *targets.Context) void {
        if (context.owned and self.ending_pages.load(.acquire)) context.host.endPages();
    }

    /// `stop`'s first check: no in-process link may be open.
    fn refuseStopWithOpenLink(self: *Server) void {
        std.Io.Threaded.mutexLockUncancelable(&self.local_links_lock);
        const open = self.local_links.items.len;
        const first = if (open > 0) self.local_links.items[0] else 0;
        std.Io.Threaded.mutexUnlock(&self.local_links_lock);
        if (open == 0) return;
        log.err("devtools: Server.stop with {d} in-process link(s) still open, the first on connection {d}: close the link (stop the MCP server) before the DevTools server", .{ open, first });
        invariant.fail(@src(), "devtools Server.stop with an in-process LocalLink (the MCP server's) still open: the link reads the server when it sends or closes, so the MCP server stops first");
    }

    fn stopThreads(self: *Server) void {
        self.stopping.store(true, .release);
        if (self.devtools_thread) |thread| {
            // The devtools thread's last task closes every connection and
            // uninstalls from every Browser.
            if (!self.postTask(StopTask, .{})) self.devtools_done.store(1, .release);
            platform.joinThread(thread);
            self.devtools_thread = null;
        }
        if (self.acceptor) |thread| {
            // Its wait has no timeout: the wake ends it.
            platform.devtoolsWake(self.accept_wake.?);
            platform.joinThread(thread);
            self.acceptor = null;
        }
        // No task runs any more: what is still queued is dropped now, before
        // the wait below - a connection the acceptor opened after StopTask
        // (its AddConnection, never run) is closed by its drop, so its
        // reader and writer end; every task's reference is let go. Later
        // posts are dropped as they come (TaskSink.post).
        self.inbox.close();
        // Readers and writers end once their connections are shut down.
        while (true) {
            const live = self.live_threads.load(.acquire);
            if (live == 0) break;
            futexIo().futexWaitTimeout(u32, &self.live_threads.raw, live, .{ .duration = .{ .raw = .fromMilliseconds(50), .clock = .awake } }) catch {};
        }
        self.closed.store(1, .release);
        futexIo().futexWake(u32, &self.closed.raw, std.math.maxInt(u32));
    }

    /// Ask the embedder to end (Browser.close, the pipe's EOF).
    pub fn requestClose(self: *Server) void {
        if (self.options.on_close) |cb| cb.run(cb.context);
        self.closed.store(1, .release);
        futexIo().futexWake(u32, &self.closed.raw, std.math.maxInt(u32));
    }

    pub fn freshToken(self: *Server) ids.Token {
        return self.browser_fetch.freshToken();
    }

    /// Every context's door, in a slice of `allocator` (the devtools thread):
    /// where a browser session's held worker requests are (F3c2c).
    pub fn contextDoors(self: *Server, allocator: Allocator) Allocator.Error![]const *worker_relay.WorkerDoor {
        const doors = try allocator.alloc(*worker_relay.WorkerDoor, self.contexts.items.len);
        for (self.contexts.items, doors) |c, *d| d.* = c.door;
        return doors;
    }

    /// Every context's BrowserSide, in a slice of `allocator` (the devtools
    /// thread, whose contexts hold them): where a browser session's held page
    /// requests are (F3c2d).
    pub fn contextSides(self: *Server, allocator: Allocator) Allocator.Error![]const *BrowserSide {
        const sides = try allocator.alloc(*BrowserSide, self.contexts.items.len);
        for (self.contexts.items, sides) |c, *d| d.* = c.side;
        return sides;
    }

    /// Chrome's DevToolsActivePort file: the port, then the browser
    /// target's path (chrome/browser/devtools/remote_debugging_server.cc
    /// WriteDevToolsActivePortFile); chromedriver and Puppeteer read it.
    fn writeActivePort(self: *Server, dir: []const u8) void {
        var path_buffer: [4096]u8 = undefined;
        const path = std.fmt.bufPrint(&path_buffer, "{s}/DevToolsActivePort", .{dir}) catch return;
        var text_buffer: [128]u8 = undefined;
        const text = std.fmt.bufPrint(&text_buffer, "{d}\n/devtools/browser/{s}", .{ self.port, self.browser_id.slice() }) catch return;
        platform.makeDirectoryPath(.from(dir)) catch {};
        platform.writeFileAtomic(.from(path), .from(text)) catch |err| log.warn("devtools: could not write {s}: {t}", .{ path, err });
    }

    // ------------------------------------------------------------------
    // The devtools thread's inbox
    // ------------------------------------------------------------------

    /// Post `value` (a struct with `fn run(*@This(), *Server) void` and an
    /// optional `fn drop(*@This(), Allocator) void`) to the devtools thread.
    /// Any thread. False when the server has stopped (the value is dropped).
    /// Run `value.run(server)` on the devtools thread. A task the inbox
    /// does not run - posted after it closed, still queued at its close, or
    /// refused for want of memory - is dropped instead: `value.drop`, which
    /// must be `pub` (Zig's @hasDecl does not see a private declaration: a
    /// private `drop` was never called, and every dropped task leaked what
    /// it held - a ClosedTask its Connection, with the Connection's Outbound,
    /// at every Server.stop that raced a reader's end; lane tpf).
    pub fn postTask(self: *Server, comptime T: type, value: T) bool {
        const Task = struct {
            server: *Server,
            value: T,

            fn run(data: ?*anyopaque) void {
                const task: *@This() = @ptrCast(@alignCast(data.?));
                const server = task.server;
                defer server.allocator.destroy(task);
                task.value.run(server);
            }

            fn drop(data: ?*anyopaque) void {
                const task: *@This() = @ptrCast(@alignCast(data.?));
                const server = task.server;
                if (comptime @hasDecl(T, "drop")) task.value.drop(server.allocator);
                server.allocator.destroy(task);
            }
        };
        const task = self.allocator.create(Task) catch {
            if (comptime @hasDecl(T, "drop")) {
                var v = value;
                v.drop(self.allocator);
            }
            return false;
        };
        task.* = .{ .server = self, .value = value };
        return self.inbox.post(.{ .run = Task.run, .drop = Task.drop, .data = task, .source = .internal });
    }

    fn devtoolsMain(context: ?*anyopaque) callconv(.c) void {
        const self: *Server = @ptrCast(@alignCast(context.?));
        var tasks: std.ArrayList(runtime.CrossThreadTask) = .empty;
        defer tasks.deinit(self.allocator);
        while (self.devtools_done.load(.acquire) == 0) {
            // Until the next post - or a navigation's wait running out.
            self.inbox.waitForWork(self.nextWatchWaitNs());
            tasks.clearRetainingCapacity();
            self.inbox.takeAll(&tasks, self.allocator) catch continue;
            for (tasks.items) |task| task.run(task.data);
            self.checkNavigateWatches();
            self.checkAbortWatches();
        }
    }

    /// How long Page.navigate waits for its tab's running script before
    /// stopping it. Chrome answers Page.navigate at once and loads a
    /// cross-site page in a new renderer while the old one spins; a
    /// same-site page waits for the hung renderer (tmp/probes/hungtab/
    /// result-chrome-2.txt). Firefox cancels content script when the user
    /// navigates away (dom.ipc.cancel_content_js_when_navigating). Every tab
    /// of a Browser shares its thread, so a script that holds it this long
    /// is stopped - never another tab's - and the navigation goes on (GH
    /// #130). A stated timing difference: Crane answers Page.navigate once
    /// the navigation starts on that thread, so at most this much later
    /// than Chrome's immediate answer while a script holds it; at once
    /// otherwise. Stopping at once instead hit the tab's next script - a
    /// host script of the new document - whenever the tab was busy but not
    /// hung (tests/devtools/fw2_navigate_holds_commands_test.zig). The
    /// marker and the navigation go between tasks (host_bridge.
    /// postSessionMessageUrgent; GH #220), so they wait only for the task
    /// running now: a page whose tasks each return is never stopped. The
    /// value is BrowserHost's, which the address bar's navigations watch
    /// with too.
    pub const navigate_hang_ms: i64 = host_bridge.navigate_hang_ms;

    /// Devtools thread: Page.navigate on `target`'s tab is on its way. A
    /// marker goes ahead of it to the Browser's thread; if the marker has
    /// not run by `navigate_hang_ms`, the thread is held, and the tab's
    /// running script - if it is the one - is stopped
    /// (host_bridge.abortTabScript).
    fn watchNavigate(self: *Server, target: *targets.Target) void {
        const marker = self.allocator.create(NavigateMarker) catch return;
        marker.* = .{ .allocator = self.allocator };
        const side = target.context.side;
        if (!host_bridge.postSessionMessageUrgent(side.host, marker, NavigateMarker.run, NavigateMarker.drop)) {
            // Dropped (its reference gone): the Browser has ended.
            marker.release();
            return;
        }
        self.navigate_watches.append(self.allocator, .{
            .context = target.context,
            .tab = target.tab,
            .deadline_ms = platform.monotonicMillis() + navigate_hang_ms,
            .marker = marker,
        }) catch marker.release();
    }

    /// How often an abort the Browser's thread kept undecided - it found a
    /// microtask checkpoint running (BrowserHost.ScriptAbort.Decision.wait)
    /// - is asked again, and for how long at most: past the checkpoint bound
    /// (ScriptAbort.microtask_bound_ns), after which a checkpoint still
    /// running is aborted where it stands.
    pub const abort_renew_ms: i64 = host_bridge.abort_renew_ms;
    pub const abort_renew_for_ms: i64 = host_bridge.abort_renew_for_ms;

    /// Devtools thread: an abort was just asked for `tab` of `context`
    /// (host_bridge.abortTabScript). Renew it every `abort_renew_ms` while
    /// the Browser's thread keeps it undecided: the interrupt that finds a
    /// checkpoint running waits instead of discarding every tab's queued
    /// jobs ([ruling cdpworker1-27]), and cannot ask for itself again: V8
    /// runs the interrupts queued while it runs them
    /// (Isolate::InvokeApiInterruptCallbacks pops until its queue is
    /// empty), so an interrupt that re-requests itself spins there and the
    /// script never moves on - the renewal has to come from another thread.
    pub fn watchAbort(self: *Server, context: *targets.Context, tab: host_bridge.TabId) void {
        const now = platform.monotonicMillis();
        for (self.abort_watches.items) |*w| {
            if (w.context != context or w.tab != tab) continue;
            w.end_ms = now + abort_renew_for_ms;
            return;
        }
        self.abort_watches.append(self.allocator, .{ .context = context, .tab = tab, .next_ms = now + abort_renew_ms, .end_ms = now + abort_renew_for_ms }) catch {};
    }

    fn checkAbortWatches(self: *Server) void {
        const now = platform.monotonicMillis();
        var i: usize = 0;
        while (i < self.abort_watches.items.len) {
            const w = &self.abort_watches.items[i];
            // Its context ended (StopTask: a Browser the server made is
            // stopped and its host freed; GH #199): nothing to renew.
            if (w.context.disposed) {
                _ = self.abort_watches.swapRemove(i);
                continue;
            }
            if (now < w.next_ms) {
                i += 1;
                continue;
            }
            if (now >= w.end_ms or !host_bridge.renewTabAbort(w.context.side.host, w.tab)) {
                _ = self.abort_watches.swapRemove(i);
                continue;
            }
            w.next_ms = now + abort_renew_ms;
            i += 1;
        }
    }

    /// The wait until the nearest navigation's deadline or abort renewal
    /// (null: none).
    fn nextWatchWaitNs(self: *Server) ?u64 {
        if (self.navigate_watches.items.len == 0 and self.abort_watches.items.len == 0) return null;
        var nearest: i64 = std.math.maxInt(i64);
        for (self.navigate_watches.items) |w| nearest = @min(nearest, w.deadline_ms);
        for (self.abort_watches.items) |w| nearest = @min(nearest, w.next_ms);
        const left = nearest - platform.monotonicMillis();
        return if (left <= 0) 0 else @as(u64, @intCast(left)) * std.time.ns_per_ms;
    }

    fn checkNavigateWatches(self: *Server) void {
        const now = platform.monotonicMillis();
        var i: usize = 0;
        while (i < self.navigate_watches.items.len) {
            const w = self.navigate_watches.items[i];
            // Started, or its context ended: nothing to watch. A guard - no
            // known path reaches a disposed context's watch here (its marker,
            // a session message, runs before any uninstall Wait, and dispose
            // drops the watches), but a StopTask that stopped a Browser the
            // server made has freed that context's host (GH #199).
            if (w.marker.started.load(.acquire) or w.context.disposed) {
                w.marker.release();
                _ = self.navigate_watches.swapRemove(i);
                continue;
            }
            if (now < w.deadline_ms) {
                i += 1;
                continue;
            }
            host_bridge.abortTabScript(w.context.side.host, w.tab);
            self.watchAbort(w.context, w.tab);
            w.marker.release();
            _ = self.navigate_watches.swapRemove(i);
        }
    }

    /// `context` goes: its navigations' waits and its aborts' renewals go
    /// with it.
    fn dropNavigateWatches(self: *Server, context: *targets.Context) void {
        var a: usize = 0;
        while (a < self.abort_watches.items.len) {
            if (self.abort_watches.items[a].context == context) {
                _ = self.abort_watches.swapRemove(a);
            } else a += 1;
        }
        var i: usize = 0;
        while (i < self.navigate_watches.items.len) {
            if (self.navigate_watches.items[i].context != context) {
                i += 1;
                continue;
            }
            self.navigate_watches.items[i].marker.release();
            _ = self.navigate_watches.swapRemove(i);
        }
    }

    // ------------------------------------------------------------------
    // Browser contexts
    // ------------------------------------------------------------------

    /// Devtools thread (or `start`, before it runs): a context for `host`.
    /// A context for `host`'s Browser - a new context's, which has no tab
    /// yet: the remote end's listener is posted to it.
    pub fn addContext(self: *Server, host: *host_bridge.BrowserHost, owned: bool) !*targets.Context {
        return self.addContextWith(host, owned, .post, null);
    }

    /// A context for `host`'s Browser. `install`: `.wait` installs the
    /// remote end's listener and returns once it has (Server.start, off the
    /// Browser thread); `.post` posts it. `first`: the context's first
    /// renderer when this is a later one of the same context (its id, and
    /// the context's own state), else null for a new context.
    fn addContextWith(self: *Server, host: *host_bridge.BrowserHost, owned: bool, install: enum { wait, post }, first: ?*targets.Context) !*targets.Context {
        const context = try self.allocator.create(targets.Context);
        errdefer self.allocator.destroy(context);
        const id = if (first) |f| f.id else self.freshToken();
        // This Browser's half of every frame id (ids.zig).
        const browser_token = self.freshToken().low() ^ self.token_high;
        // Its Browser's workers' door (worker_relay.zig), which the side
        // installs on the Browser's scope with itself. It knows the token:
        // a dedicated worker's thread names its held requests' frame by it.
        const door = try worker_relay.WorkerDoor.create(self.allocator, .{ .context = self, .post = postWorkerEvent }, browser_token, self.browser_fetch);
        errdefer door.release();
        const side = try BrowserSide.create(self.allocator, host, browser_token, id.text, .{ .context = self, .post = postTargetEvent });
        errdefer side.release();
        side.worker_door = door.retain();
        context.* = .{ .id = id, .host = host, .side = side, .owned = owned, .door = door, .primary = first };
        try self.contexts.append(self.allocator, context);
        // The sessions already waiting for new workers hold this Browser's.
        self.updateWorkerHolds();
        switch (install) {
            .wait => browser_side.installAndWait(side),
            .post => browser_side.InstallTask.post(side) catch |err| log.warn("devtools: the Browser did not take the remote end's listener: {t}", .{err}),
        }
        return context;
    }

    /// The browser context `id` names (null: the default one): its first
    /// renderer, which keeps the context's own state (targets.Context).
    pub fn findContext(self: *Server, id: ?[]const u8) ?*targets.Context {
        const wanted = id orelse return self.default_context;
        for (self.contexts.items) |c| if (!c.disposed and c.primary == null and c.id.eql(wanted)) return c;
        return null;
    }

    /// The renderer of `context` (a context's first renderer) that a new
    /// tab goes to (RendererPool.place): an idle one, else a new one while
    /// the context runs fewer than its limit, else the one with the fewest
    /// tabs. A tab's count: its page target, made or pending. A context with
    /// no Profile to share keeps its first renderer.
    pub fn placeTab(self: *Server, context: *targets.Context) !*targets.Context {
        invariant.assert(context.primary == null, @src());
        if (context.profile == null or context.limit <= 1) {
            // Its one renderer crashed (GH #420), or ended with its last tab
            // (GH #196): a new one replaces it, as Chrome starts a renderer
            // for a new tab when none is live.
            if (context.crashed or context.retired) try self.reviveRenderer(context);
            return context;
        }
        var renderers: std.ArrayList(*targets.Context) = .empty;
        defer renderers.deinit(self.allocator);
        var tabs: std.ArrayList(u32) = .empty;
        defer tabs.deinit(self.allocator);
        for (self.contexts.items) |c| {
            // A crashed renderer takes no tab (GH #418), as Chrome places a
            // new tab in a live process; nor one that ended (GH #196).
            if (c.disposed or c.crashed or c.retired or c.group() != context) continue;
            var count: u32 = 0;
            for (self.target_list.items) |t| {
                if (t.context == c and t.type == .page) count += 1;
            }
            try renderers.append(self.allocator, c);
            try tabs.append(self.allocator, count);
        }
        return switch (host_bridge.RendererPool.place(tabs.items, context.limit)) {
            .renderer => |i| renderers.items[i],
            // A renderer of the context that ended with its last tab starts
            // again first (its record kept): else a new one.
            .new => for (self.contexts.items) |c| {
                if (c.retired and !c.disposed and c.group() == context) {
                    try self.reviveRenderer(c);
                    break c;
                }
            } else self.startRenderer(context),
        };
    }

    /// Devtools thread: `context`'s renderer has no target left - no tab,
    /// made or pending, no frame, no worker - so its Browser ends: its
    /// thread, its engine instance, its heap. All three browsers end an
    /// unused content process, and none keeps the session's web state in
    /// it (cookies and storage are the browser process's, Gecko's parent's,
    /// WebKit's network process's):
    /// - Blink, once no frame, keep-alive, worker or navigation refers to it
    ///   (content/browser/renderer_host/render_process_host_impl.cc,
    ///   RenderProcessHostImpl::Cleanup; chromium 354778f756b8);
    /// - Gecko, once no tab keeps it alive (dom/ipc/ContentParent.cpp
    ///   MaybeBeginShutDown: mKeepAlivesPerBrowserId empty), at once by
    ///   default (dom.ipc.processReuse.unusedGraceMs 0); a pool is kept only
    ///   where dom.ipc.keepProcessesAlive.<type> says, which all.js sets for
    ///   privileged about: pages alone (firefox 4be2d223d1d8);
    /// - WebKit, once it has no page, suspended or provisional page, frame
    ///   or service worker (Source/WebKit/UIProcess/WebProcessProxy.cpp
    ///   maybeShutDown, canTerminateAuxiliaryProcess), unless the client
    ///   opted into the WebProcessCache (usesWebProcessCache, false by
    ///   default; Safari's, up to 30 min on Cocoa; WebKit 3da0d77f2e06).
    /// Crane's renderer is a Browser - a thread with its own engine instance
    /// and heap - whose context's web state is its Profile's, so ending it
    /// loses nothing, as in all three; a cache of ended renderers, Safari's
    /// opt-in, would keep exactly what GH #196 is about. A client that
    /// opens pages in fresh contexts and never disposes them -
    /// chrome-devtools-mcp's isolated contexts - kept a Browser for every
    /// context it ever used (GH #196). The record stays, `retired`; the
    /// context's next tab starts a renderer again (`placeTab`,
    /// `reviveRenderer`). Only a renderer the server made, of a context whose
    /// web state is its Profile's (which outlives it): never the embedder's,
    /// nor during a shutdown, nor while a tab whose making was cancelled is
    /// still to be made and closed on it. At once, with no delay, as Gecko's
    /// default and WebKit's without a cache: Chrome
    /// delays a renderer's end only for a deleted SUBFRAME, for same-site
    /// reuse by a later subframe (render_frame_host_impl.cc: DelayProcessShutdown
    /// only `if (!is_main_frame() && IsActive())`, kSubframeProcessShutdownDelay
    /// 2 s), and only on Mac and Windows (render_process_host_impl.cc,
    /// ShouldDelayProcessShutdown); a closed tab's renderer ends at Cleanup.
    /// Crane has no out-of-process subframe.
    pub fn retireIfUnused(self: *Server, context: *targets.Context) void {
        if (!context.owned or context.disposed or context.crashed or context.retired) return;
        if (context.group().profile == null) return;
        if (self.stopping.load(.acquire) or self.ending_pages.load(.acquire)) return;
        for (self.target_list.items) |t| if (t.context == context) return;
        for (self.cancelled_tabs.items) |c| if (c.context == context) return;
        context.retired = true;
        self.dropNavigateWatches(context);
        // Its listener goes, then the Browser - with no page, at once.
        browser_side.uninstallAndWaitAborting(context.side, 0);
        context.host.end();
    }

    /// A new renderer of `context`: a Browser on its own thread made with
    /// the context's Profile and configuration, its own first page closed
    /// (a renderer has the tabs placed on it, no other), the remote end's
    /// listener posted to it.
    fn startRenderer(self: *Server, context: *targets.Context) !*targets.Context {
        var config = self.options.context_config;
        // A shared Profile is in memory only (Browser.init refuses one with
        // a profile directory): the context's own state is its Profile's.
        config.profile_dir = null;
        config.profile = context.profile;
        var rules: ?ProxyRules = null;
        defer if (rules) |*r| r.deinit();
        if (context.proxy_server) |proxy| {
            rules = try ProxyRules.parse(self.allocator, proxy, context.proxy_bypass orelse "");
            config.proxy = .{ .rules = &rules.? };
        }
        const host = try host_bridge.BrowserHost.start(self.allocator, config);
        const CloseFirstPage = struct {
            fn run(_: ?*anyopaque, b: *host_bridge.Browser) void {
                const first = b.hostTraversableId() orelse return;
                b.closeTab(first, .{}) catch |err| log.warn("devtools: a new renderer's first page did not close: {t}", .{err});
            }
        };
        host.call(null, CloseFirstPage.run) catch {};
        const renderer = self.addContextWith(host, true, .post, context) catch |err| {
            host.stop();
            return err;
        };
        if (self.insecure_certs) |ignore| @import("domains/security.zig").InsecureCertsTask.post(renderer.side, ignore);
        self.updatePopupHolds();
        return renderer;
    }

    const ProxyRules = @import("fetch").network.NetworkContext.ProxyRules;

    pub fn contextOfSide(self: *Server, side: *BrowserSide) ?*targets.Context {
        for (self.contexts.items) |c| if (c.side == side) return c;
        return null;
    }

    /// The context whose workers' door is `door` (a door a retained relay
    /// names: its address is not reused while the event lives).
    fn contextOfDoor(self: *Server, door: *worker_relay.WorkerDoor) ?*targets.Context {
        for (self.contexts.items) |c| if (c.door == door) return c;
        return null;
    }

    /// Devtools thread: dispose a context (Target.disposeBrowserContext, a
    /// disposeOnDetach connection's end): its targets go - detachedFromTarget
    /// for their sessions, targetDestroyed for the discoverers - then its
    /// Browser stops.
    pub fn disposeContext(self: *Server, context: *targets.Context) void {
        // A context is disposed with every renderer it runs: its later ones
        // first, its first last (it keeps the context's own state).
        const first = context.group();
        var i = self.contexts.items.len;
        while (i > 0) {
            i -= 1;
            const c = self.contexts.items[i];
            if (c != first and c.group() == first) self.disposeRenderer(c);
        }
        self.disposeRenderer(first);
    }

    fn disposeRenderer(self: *Server, context: *targets.Context) void {
        if (context.disposed) return;
        context.disposed = true;
        // A shutdown's: nothing below waits on its page.
        self.endPagesIfEnding(context);
        // Its workers post nothing more, and none is held from now on
        // (ruling cdpworker1-3); the targets below release the ones held.
        context.door.close();
        // A context's first renderer: its Profile's workers open nothing
        // from now on (WorkerDoor.installOnProfile).
        if (context.primary == null) if (context.profile) |p| worker_relay.WorkerDoor.uninstallFromProfile(p.scope);
        // A Browser the server made ends with it (below): its targets' own
        // connections are told the renderer went (endTargetConnection).
        self.ending_renderer = if (context.owned) context else null;
        // One target at a time, found afresh: a removal takes a tab's pair
        // (and their sessions) out of the lists at once, so no index into
        // them survives it (lane cdpr's G12: the backward walk read past the
        // list's end on Target.disposeBrowserContext).
        while (self.lastTargetOf(context)) |target| self.removeTarget(target, true);
        self.ending_renderer = null;
        self.dropNavigateWatches(context);
        browser_side.uninstallAndWaitAborting(context.side, stopAbortAfterMs(context));
        if (context.owned) context.host.stop();
    }

    fn freeContext(self: *Server, context: *targets.Context) void {
        self.dropNavigateWatches(context);
        // Its cancelled tabs went with its Browser.
        var i: usize = 0;
        while (i < self.cancelled_tabs.items.len) {
            if (self.cancelled_tabs.items[i].context == context) _ = self.cancelled_tabs.swapRemove(i) else i += 1;
        }
        context.door.close();
        if (!context.disposed) {
            context.disposed = true;
            self.endPagesIfEnding(context);
            browser_side.uninstallAndWaitAborting(context.side, stopAbortAfterMs(context));
            if (context.owned) context.host.stop();
        }
        // Its Profile's slot lets go of the door first (a context's first
        // renderer: WorkerDoor.installOnProfile), while the Profile stands.
        if (context.primary == null) if (context.profile) |p| worker_relay.WorkerDoor.uninstallFromProfile(p.scope);
        // The server's reference: a task still posted to the Browser's thread
        // that names the side holds it until it has run (GH #199).
        context.side.release();
        context.door.release();
        if (context.crash_jar_owned) if (context.crash_jar) |jar| browser_side.CrashKeep.freeJar(self.allocator, jar);
        if (context.download_path) |p| self.allocator.free(p);
        if (context.proxy_server) |p| self.allocator.free(p);
        if (context.proxy_bypass) |p| self.allocator.free(p);
        // The server's reference to a Profile it made: its renderers hold
        // their own while their Browsers run.
        if (context.profile_owned) context.profile.?.release();
        self.allocator.destroy(context);
    }

    // ------------------------------------------------------------------
    // Targets
    // ------------------------------------------------------------------

    /// The newest target of `context`, or null.
    fn lastTargetOf(self: *Server, context: *targets.Context) ?*targets.Target {
        var i = self.target_list.items.len;
        while (i > 0) {
            i -= 1;
            if (self.target_list.items[i].context == context) return self.target_list.items[i];
        }
        return null;
    }

    /// The newest session that `matches(session, key)`, or null: what a
    /// removal loop asks again after each removal (`detach` takes a
    /// session's children with it, so no index survives one).
    fn lastSessionWhere(self: *Server, key: anytype, comptime matches: fn (*targets.Session, @TypeOf(key)) bool) ?*targets.Session {
        var i = self.sessions.items.len;
        while (i > 0) {
            i -= 1;
            if (matches(self.sessions.items[i], key)) return self.sessions.items[i];
        }
        return null;
    }

    fn sessionOnTarget(s: *targets.Session, target: *targets.Target) bool {
        return s.target == target;
    }

    fn sessionChildOf(s: *targets.Session, parent: *targets.Session) bool {
        return s.parent == parent;
    }

    fn sessionOfConnection(s: *targets.Session, connection_id: u32) bool {
        return s.connection_id == connection_id;
    }

    pub fn findTarget(self: *Server, id: []const u8) ?*targets.Target {
        for (self.target_list.items) |t| if (t.id.eql(id)) return t;
        return null;
    }

    pub fn pageTargetOf(self: *Server, context: *targets.Context, tab: host_bridge.TabId) ?*targets.Target {
        for (self.target_list.items) |t| if (t.context == context and t.tab == tab and t.type == .page) return t;
        return null;
    }

    /// A tab became known (host event tab_created): its tab and page
    /// targets, targetCreated for the discoverers, auto-attach.
    ///
    /// `pending`: made for Target.createTarget before its tab exists
    /// (targets.PendingTab); the tab's own tab_created then finds it and
    /// sends what waited (`tabArrived`).
    pub fn addTab(self: *Server, context: *targets.Context, tab: host_bridge.TabId, opener_tab: ?host_bridge.TabId, opened_by_page: bool, pending: bool) void {
        if (self.pageTargetOf(context, tab)) |existing| {
            if (existing.pending != null) self.tabArrived(existing);
            return;
        }
        // A tab made for a createTarget whose target was closed first: never
        // reported (CreatedTab closes it).
        if (self.isCancelledTab(context, tab)) return;
        const page = self.allocator.create(targets.Target) catch return;
        const tab_target = self.allocator.create(targets.Target) catch {
            self.allocator.destroy(page);
            return;
        };
        const window_id = self.next_window_id;
        self.next_window_id += 1;
        const opener: ?ids.Token = if (opener_tab) |o| ids.frameId(context.side.token, o) else null;
        page.* = .{
            .id = ids.frameId(context.side.token, tab),
            .type = .page,
            .context = context,
            .tab = tab,
            .url = self.allocator.dupe(u8, "about:blank") catch return,
            .title = &.{},
            .display_url = self.allocator.dupe(u8, "about:blank") catch return,
            .opener = opener,
            .opened_by_page = opened_by_page,
            .partner = tab_target,
            .window_id = window_id,
            .held = self.wouldWait(context),
            .pending = if (pending) self.allocator.create(targets.PendingTab) catch null else null,
        };
        if (page.pending) |p| p.* = .{};
        tab_target.* = .{
            .id = self.freshToken(),
            .type = .tab,
            .context = context,
            .tab = tab,
            // Chrome's new tab target has no URL until its page commits
            // (vue-e2e protocol log l.103: url ""); its page target's is
            // about:blank from the start.
            .url = self.allocator.alloc(u8, 0) catch return,
            .title = &.{},
            .opener = opener,
            .opened_by_page = opened_by_page,
            .partner = page,
            .window_id = window_id,
        };
        self.target_list.append(self.allocator, tab_target) catch return;
        self.target_list.append(self.allocator, page) catch return;

        // Target.targetCreated to the discoverers (Chrome: TargetHandler::
        // DevToolsAgentHostCreated), tab first.
        for (self.sessions.items) |s| {
            const filter = s.discover orelse continue;
            for ([_]*targets.Target{ tab_target, page }) |t| {
                if (filter.matches(t.type)) s.emit(protocol.Target.targetCreated, .{ .targetInfo = targets.targetInfo(t) });
            }
        }
        // Auto-attach: browser sessions to whichever of the two their filter
        // takes; tab sessions of... none yet (the tab is new).
        var i: usize = 0;
        while (i < self.sessions.items.len) : (i += 1) {
            const s = self.sessions.items[i];
            if (s.kind != .browser or !s.auto_attach.enabled) continue;
            if (s.target != null) continue;
            for ([_]*targets.Target{ tab_target, page }) |t| {
                if (!s.auto_attach.filter.matches(t.type)) continue;
                if (t.context != context and !self.contextVisibleTo(s, t.context)) continue;
                _ = self.attach(s, t, s.auto_attach.wait_for_debugger) catch continue;
            }
        }
    }

    /// The tab of pending page target `target` is made: its sessions'
    /// attaches and messages go to the Browser's thread, in the order they
    /// came (targets.PendingTab).
    fn tabArrived(self: *Server, target: *targets.Target) void {
        const pending = target.pending orelse return;
        target.pending = null;
        defer pending.destroy(self.allocator);
        const side = target.context.side;
        for (pending.queue.items) |q| {
            // A crashed tab's reload (GH #420): the tab is let go after the
            // attaches before it, its session (if it stays) answered.
            if (q.revive) |id| {
                const page = if (q.session) |session| session.page else null;
                if (page) |p| _ = p.link.expect(id);
                browser_side.ReviveReloadTask.post(side, target.tab, page, id, q.revive_reloads) catch {
                    if (page) |p| p.link.answered(id);
                    if (q.session) |session| dispatch.sendError(session.link, id, @backingInt(json_rpc.Code.server_error), "Target closed", null);
                };
                continue;
            }
            const session = q.session orelse continue;
            const page = session.page orelse continue;
            if (q.raw) |raw| {
                // Its answer is awaited on the half's link (`rendererCrashed`).
                const id = self.messageId(raw);
                if (id) |i| _ = page.link.expect(i);
                browser_side.MessageTask.post(side, page, raw) catch {
                    if (id) |i| page.link.answered(i);
                    dispatch.sendError(session.link, id, @backingInt(json_rpc.Code.server_error), "Target closed", null);
                };
            } else {
                browser_side.AttachTask.post(side, page) catch {
                    page.discard();
                    session.page = null;
                };
            }
        }
    }

    /// The id of the command `raw` is, for an error answer (null: none).
    fn messageId(self: *Server, raw: []const u8) ?i64 {
        var arena_state = std.heap.ArenaAllocator.init(self.allocator);
        defer arena_state.deinit();
        const parsed = json_rpc.parse(arena_state.allocator(), raw) catch return null;
        return switch (parsed) {
            .command => |c| c.id,
            .failure => |f| f.id,
        };
    }

    /// Every hold a blocking fetch of `tab` waits in that its page sessions'
    /// Fetch interception has, let go as a detach lets it go: the tab is
    /// closing while its Browser's thread waits in it (GH #130).
    pub fn releaseBlockingHolds(self: *Server, context: *targets.Context, tab: host_bridge.TabId) void {
        for (self.sessions.items) |s| {
            const page = s.page orelse continue;
            const t = s.target orelse continue;
            if (t.context != context or t.tab != tab or t.pending != null) continue;
            fetch_interception.release(context.side, page, .blocking);
        }
    }

    /// The page sessions of `tab` are closing: what they sent that the
    /// Browser's thread has not run is dropped there (PageSession.closing).
    pub fn markClosing(self: *Server, context: *targets.Context, tab: host_bridge.TabId) void {
        for (self.sessions.items) |s| {
            const page = s.page orelse continue;
            const t = s.target orelse continue;
            if (t.context != context or t.tab != tab or t.pending != null) continue;
            page.closing.store(true, .release);
        }
    }

    /// Target.closeTarget on a page or tab target whose tab is not made yet:
    /// the making is cancelled - the tab, once made, is closed and never
    /// reported - and both targets go now, their sessions detached.
    pub fn cancelPendingTab(self: *Server, page: *targets.Target) void {
        self.cancelled_tabs.append(self.allocator, .{ .context = page.context, .tab = page.tab }) catch {};
        self.removeTarget(page, true);
    }

    pub fn isCancelledTab(self: *Server, context: *targets.Context, tab: host_bridge.TabId) bool {
        for (self.cancelled_tabs.items) |c| if (c.context == context and c.tab == tab) return true;
        return false;
    }

    /// The cancelled tab's making ended (made, or not): it is forgotten.
    pub fn forgetCancelledTab(self: *Server, context: *targets.Context, tab: host_bridge.TabId) bool {
        for (self.cancelled_tabs.items, 0..) |c, i| if (c.context == context and c.tab == tab) {
            _ = self.cancelled_tabs.swapRemove(i);
            return true;
        };
        return false;
    }

    fn contextVisibleTo(self: *Server, session: *targets.Session, context: *targets.Context) bool {
        _ = .{ self, session, context };
        // Chrome's browser session sees every context's targets.
        return true;
    }

    /// Whether a new tab of `context` will be reported waiting: some
    /// session auto-attaches with waitForDebuggerOnStart.
    pub fn wouldWait(self: *Server, context: *targets.Context) bool {
        _ = context;
        for (self.sessions.items) |s| {
            if (s.kind == .browser and s.auto_attach.enabled and s.auto_attach.wait_for_debugger) return true;
        }
        return false;
    }

    /// Tell every Browser whether the tabs its pages open start held: while
    /// any browser session auto-attaches with waitForDebuggerOnStart.
    pub fn updatePopupHolds(self: *Server) void {
        for (self.contexts.items) |c| {
            if (c.disposed) continue;
            const hold = self.wouldWait(c);
            if (c.side.wait_for_debugger.load(.acquire) != hold) browser_side.HoldPopupsTask.post(c.side, hold);
        }
    }

    /// Devtools thread: a tab's targets go - with `with_partner`, both of
    /// them, the PAGE target first: its sessions detach (the page child's
    /// detachedFromTarget goes to the tab session it was auto-attached on)
    /// and its targetDestroyed goes, then the tab target's sessions detach
    /// (detachedFromTarget on the browser session) and its targetDestroyed.
    /// Chrome's order (tmp/plans/cdp1-evidence/vue-e2e.protocol.log.gz, a
    /// tab closing: targetInfoChanged page attached:false, detachedFromTarget
    /// of the page session on the tab session, targetDestroyed page,
    /// targetInfoChanged tab attached:false, detachedFromTarget of the tab
    /// session on the browser session): the page's WebContents goes before
    /// its tab's agent host (content/browser/devtools/protocol/
    /// target_handler.cc DevToolsAgentHostDestroyed per host). Removing the
    /// tab first detached the page child with its parent, unannounced, and
    /// Puppeteer kept its CDPSession (lane cdpr's G7).
    pub fn removeTarget(self: *Server, target: *targets.Target, with_partner: bool) void {
        if (with_partner) if (target.partner) |partner| {
            const page = if (target.type == .page) target else partner;
            const tab = if (target.type == .page) partner else target;
            self.removeTarget(page, false);
            self.removeTarget(tab, false);
            return;
        };
        // A connection whose own session is on this target (/devtools/page/
        // <id>) ends with it, before the session goes (GH #423).
        for (self.sessions.items) |s| {
            if (s.implicit and s.target == target) self.endTargetConnection(s);
        }
        while (self.lastSessionWhere(target, sessionOnTarget)) |s| self.detach(s, true);
        for (self.sessions.items) |s| {
            const filter = s.discover orelse continue;
            if (filter.matches(target.type)) s.emit(protocol.Target.targetDestroyed, .{ .targetId = target.id.slice() });
        }
        for (self.target_list.items, 0..) |t, at| if (t == target) {
            _ = self.target_list.orderedRemove(at);
            break;
        };
        if (target.partner) |p| p.partner = null;
        for (self.target_list.items) |t| if (t.parent_target == target) {
            t.parent_target = null;
        };
        const context = target.context;
        self.freeTarget(target);
        // Its renderer's last target gone: the renderer ends (GH #196).
        self.retireIfUnused(context);
    }

    /// Devtools thread: `session` is a connection's own session on a target
    /// that is going (removeTarget, before the session is freed). Chrome's
    /// DevToolsHttpHandler does this in DevToolsAgentHostClientImpl::
    /// AgentHostClosed (content/browser/devtools/devtools_http_handler.cc,
    /// BSD-3; the design, not the code): it sends Inspector.detached
    /// {reason: "target_closed"} on the connection, forgets its agent host -
    /// a message that comes later is dropped, never answered - and closes
    /// the connection (ServerWrapper::Close: the TCP end, no WebSocket close
    /// frame). Chrome 157 does exactly that on a closed target's page socket
    /// (tmp/probes/cdp417/result-chrome-1.txt, -2.txt, -3.txt). When the
    /// target's renderer ENDS, it sends Inspector.detached {reason: "Render
    /// process gone."} first, from RenderFrameDevToolsAgentHost::
    /// RenderProcessExited: a tab alone in its process closed (result-chrome-
    /// 2.txt F), a context disposed (result-chrome-3.txt G). A popup that
    /// shares its opener's process gets target_closed alone (result-chrome-
    /// 2.txt E). A Crane renderer is a Browser on a thread of its own, and it
    /// outlives its last tab - the pool gives an idle one the next tab
    /// (placeTab, RendererPool.place), and Browser.releaseIfNoTabLeft keeps
    /// it - so a tab's close ends none and sends target_closed alone; the
    /// Browsers a context's disposal stops (disposeRenderer, a context the
    /// server made) are renderers that end, and their targets' connections
    /// hear "Render process gone." first. A crashed target's do not (GH
    /// #418): its renderer ended at the crash, which RenderProcessExited
    /// told as Inspector.targetCrashed (its crash branch, InspectorHandler::
    /// TargetCrashed, sends no "Render process gone."), and nothing exits
    /// again when the target closes or its context goes - Chrome 157 sends a
    /// crashed tab's page socket target_closed alone on Target.closeTarget
    /// and on Target.disposeBrowserContext (tmp/oom418-probe/probe3.mjs ->
    /// result-chrome-closed.txt I, J).
    ///
    /// Before this the connection stayed open, pointing at the session freed
    /// next: its next message was dispatched on freed memory (the devtools
    /// thread faulted in dispatch.sendError), and a client that kept such
    /// sockets open leaked a descriptor and two threads per closed target.
    fn endTargetConnection(self: *Server, session: *targets.Session) void {
        const connection = self.connectionById(session.connection_id) orelse return;
        if (connection.implicit_session != session) return;
        const renderer_gone = if (self.ending_renderer) |renderer| (if (session.target) |t| t.context == renderer and !t.crashed else false) else false;
        // Its own command ended its target: after that command's answer.
        if (session == self.running) {
            self.running_ends_connection = renderer_gone;
            return;
        }
        endConnectionOf(session, connection, renderer_gone);
    }

    fn endConnectionOf(session: *targets.Session, connection: *Connection, renderer_gone: bool) void {
        if (renderer_gone) session.emit(protocol.Inspector.detached, .{ .reason = "Render process gone." });
        session.emit(protocol.Inspector.detached, .{ .reason = "target_closed" });
        // Its messages from now on find no session and are dropped
        // (handleMessage), as Chrome's with agent_host_ null.
        connection.implicit_session = null;
        // The writer writes what is queued - the event last; whatever the
        // session's Browser thread still sends is dropped - then shuts the
        // connection, which ends the reader, whose ClosedTask unlists it.
        connection.outbound.finish();
    }

    fn freeTarget(self: *Server, target: *targets.Target) void {
        if (target.crash_tab) |kept| browser_side.CrashKeep.freeTab(self.allocator, kept);
        if (target.relay) |relay| relay.release();
        if (target.pending) |pending| pending.destroy(self.allocator);
        self.allocator.free(target.url);
        self.allocator.free(target.display_url);
        self.allocator.free(target.title);
        target.waiting.deinit(self.allocator);
        self.allocator.destroy(target);
    }

    /// A target's URL or title changed: targetInfoChanged to the
    /// discoverers (TargetHandler::DevToolsAgentHostChanged).
    fn targetChanged(self: *Server, target: *targets.Target) void {
        for (self.sessions.items) |s| {
            const filter = s.discover orelse continue;
            if (filter.matches(target.type)) s.emit(protocol.Target.targetInfoChanged, .{ .targetInfo = targets.targetInfo(target) });
        }
    }

    // ------------------------------------------------------------------
    // Sessions
    // ------------------------------------------------------------------

    /// Attach a new session of `parent`'s connection to `target`, announced
    /// on `parent` (Target.attachedToTarget). `waiting`: reported
    /// waitingForDebugger (a new target under waitForDebuggerOnStart).
    pub fn attach(self: *Server, parent: *targets.Session, target: *targets.Target, waiting: bool) !*targets.Session {
        const id = self.freshToken();
        const connection = self.connectionById(parent.connection_id) orelse return error.ConnectionGone;
        const link = try outbound.SessionLink.create(self.allocator, connection.outbound, id.slice());
        errdefer link.release();
        link.is_local = connection.transport == .local;
        const session = try self.allocator.create(targets.Session);
        errdefer self.allocator.destroy(session);
        // What holds is the tab's first navigation, kept on its page target:
        // a session on the tab target waits for its page's hold. Chrome
        // reports the TAB attached waitingForDebugger: true and its page
        // child false (vue-e2e protocol log: Puppeteer's tab session, then
        // its runIfWaitingForDebugger releases the tab - lane cdpr's G1).
        const hold = holdOf(target);
        const wait_now = waiting and hold.held;
        session.* = .{
            .id = id,
            .implicit = false,
            .kind = switch (target.type) {
                .page => .page,
                .tab => .tab,
                .browser => .browser,
                .worker, .shared_worker, .service_worker => .worker,
            },
            .connection_id = parent.connection_id,
            .link = link,
            .target = target,
            .parent = parent,
            .waiting = wait_now,
            .server = self,
        };
        try self.sessions.append(self.allocator, session);
        self.noteAttached(target);
        if (wait_now) hold.waiting.append(self.allocator, id) catch {};
        // The event that creates the session goes before anything on it.
        parent.emit(protocol.Target.attachedToTarget, .{
            .sessionId = id.slice(),
            .targetInfo = targets.targetInfo(target),
            .waitingForDebugger = wait_now,
        });
        if (session.kind == .page) self.attachPage(session, target);
        if (session.kind == .worker) self.attachWorker(session, target);
        return session;
    }

    /// Target.attachToBrowserTarget: another browser session on `parent`'s
    /// connection, announced on `parent`.
    pub fn attachBrowserSession(self: *Server, parent: *targets.Session) !*targets.Session {
        const connection = self.connectionById(parent.connection_id) orelse return error.ConnectionGone;
        const id = self.freshToken();
        const link = try outbound.SessionLink.create(self.allocator, connection.outbound, id.slice());
        errdefer link.release();
        link.is_local = connection.transport == .local;
        const session = try self.allocator.create(targets.Session);
        errdefer self.allocator.destroy(session);
        session.* = .{ .id = id, .implicit = false, .kind = .browser, .connection_id = parent.connection_id, .link = link, .parent = parent, .server = self };
        try self.sessions.append(self.allocator, session);
        parent.emit(protocol.Target.attachedToTarget, .{
            .sessionId = id.slice(),
            .targetInfo = .{ .targetId = self.browser_id.slice(), .type = "browser", .title = "", .url = "", .attached = true, .canAccessOpener = false },
            .waitingForDebugger = false,
        });
        return session;
    }

    /// The connection's own session for /devtools/page/<id>.
    fn attachImplicitPage(self: *Server, connection: *Connection, target: *targets.Target) !void {
        const link = try outbound.SessionLink.create(self.allocator, connection.outbound, "");
        errdefer link.release();
        const session = try self.allocator.create(targets.Session);
        errdefer self.allocator.destroy(session);
        session.* = .{
            .id = self.freshToken(),
            .implicit = true,
            .kind = if (target.type == .page) .page else .worker,
            .connection_id = connection.id,
            .link = link,
            .target = target,
            .server = self,
        };
        try self.sessions.append(self.allocator, session);
        self.noteAttached(target);
        connection.implicit_session = session;
        if (session.kind == .worker) self.attachWorker(session, target) else self.attachPage(session, target);
    }

    /// A worker session's worker-thread half, attached through the worker's
    /// inspector channel (worker_session.zig). A worker that is ending takes
    /// no attach: its end detaches the session.
    fn attachWorker(self: *Server, session: *targets.Session, target: *targets.Target) void {
        const relay = target.relay orelse return;
        const half = worker_session.WorkerSession.allocate(self.allocator, session.link, relay, session.id) catch return;
        _ = worker_session.AttachTask.post(half);
        session.worker = half;
    }

    fn attachPage(self: *Server, session: *targets.Session, target: *targets.Target) void {
        // A crashed tab has no Browser to attach on: the session has no page
        // half until the tab is reloaded (`reviveTab`), and its commands are
        // answered or wait as Chrome's (`handleCrashed`) - Chrome attaches a
        // session to a crashed tab all the same (probe result-chrome-
        // attach.txt).
        if (target.crashed) {
            // Its own state from now on is kept for the reload (GH #420): a
            // half, not attached, with nothing carried yet.
            const page = self.pageHalf(session, target) catch return;
            page.carried = self.allocator.create(page_domains.Carried) catch {
                page.discard();
                return;
            };
            page.carried.?.* = .{};
            session.page = page;
            return;
        }
        const page = self.pageHalf(session, target) catch return;
        // Its tab not made yet: the attach waits with the target's queue.
        if (target.pending) |pending| {
            pending.queueAttach(self.allocator, session) catch {
                page.discard();
                return;
            };
            session.page = page;
            return;
        }
        browser_side.AttachTask.post(target.context.side, page) catch {
            page.discard();
            return;
        };
        session.page = page;
    }

    /// A page half for `session` on `target`'s tab, not attached, with a
    /// link of its own on the session's connection (GH #420): it notes the
    /// commands sent to the page until their answers pass, and the page's
    /// crash ends it - nothing more of a dead renderer reaches the client -
    /// while the session's own link goes on (`rendererCrashed`).
    fn pageHalf(self: *Server, session: *targets.Session, target: *targets.Target) Allocator.Error!*PageSession {
        const link = try self.halfLink(session);
        // PageSession.allocate takes its own reference.
        defer link.release();
        return PageSession.allocate(self.allocator, link, target.tab, target.id);
    }

    /// A page half's link on `session`'s connection (`pageHalf`). OWNED.
    fn halfLink(self: *Server, session: *targets.Session) Allocator.Error!*outbound.SessionLink {
        const link = try outbound.SessionLink.create(self.allocator, session.link.outbound, session.link.sessionId());
        link.is_local = session.link.is_local;
        link.tracks = true;
        return link;
    }

    /// Detach `session`: its Browser-thread half goes, detachedFromTarget
    /// goes to its parent (`notify`), and the sessions it auto-attached
    /// detach with it.
    pub fn detach(self: *Server, session: *targets.Session, notify: bool) void {
        // Its children first (each found afresh: a child's own children go
        // with it).
        while (self.lastSessionWhere(session, sessionChildOf)) |child| self.detach(child, false);
        // The target's last session going: targetInfoChanged (attached
        // false) to the discoverers, before the detachedFromTarget (Chrome's
        // order in the vue-e2e log, removeTarget).
        if (session.target) |t| {
            t.attached_sessions -|= 1;
            if (t.attached_sessions == 0) self.targetChanged(t);
        }
        // Nothing of its page half reaches the client after its
        // detachedFromTarget: the half's link ends here, before that event is
        // queued, and an answer the half sends later - for a command posted
        // before the detach, which still runs on the Browser's thread ahead
        // of the half's DetachTask - goes nowhere (GH #613). Chrome's
        // DevToolsSession ends on the UI thread with the detach, and a
        // renderer's reply that comes after it finds no session to carry it.
        if (session.page) |page| page.link.end();
        if (notify) if (session.parent) |parent| {
            if (session.target) |t| parent.emit(protocol.Target.detachedFromTarget, .{ .sessionId = session.id.slice(), .targetId = t.id.slice() });
        };
        for (self.sessions.items, 0..) |s, at| if (s == session) {
            _ = self.sessions.orderedRemove(at);
            break;
        };
        if (session.target) |t| {
            if (session.waiting) self.doneWaiting(t, session.id);
        }
        const waited_for_workers = session.auto_attach.enabled and session.auto_attach.wait_for_debugger;
        self.releaseSession(session);
        // Ended by its own command: freed once that command is answered
        // (`running`; GH #423).
        if (session == self.running) self.running_detached = true else self.destroySession(session);
        if (waited_for_workers) self.updateWorkerHolds();
    }

    /// Devtools thread, after `session`'s Target or Browser command
    /// (handleMessage): what its command ended (`running`) - its
    /// connection, then the session itself.
    fn finishRunning(self: *Server, session: *targets.Session) void {
        self.running = null;
        if (self.running_ends_connection) |renderer_gone| {
            self.running_ends_connection = null;
            if (self.connectionById(session.connection_id)) |connection| {
                if (connection.implicit_session == session) endConnectionOf(session, connection, renderer_gone);
            }
        }
        if (self.running_detached) {
            self.running_detached = false;
            self.running_halves.letGo();
            self.destroySession(session);
        }
    }

    /// A session attached to `target`: its first makes it `attached`, which
    /// the discoverers hear (targetInfoChanged) before the attachedToTarget
    /// (Chrome: TargetHandler::DevToolsAgentHostAttached; the vue-e2e log's
    /// targetInfoChanged attached:true, then attachedToTarget).
    fn noteAttached(self: *Server, target: *targets.Target) void {
        target.attached_sessions += 1;
        if (target.attached_sessions == 1) self.targetChanged(target);
    }

    /// The target whose `held` and `waiting` decide a session's wait on
    /// `target`: the tab's page target for a tab target (the hold is the
    /// tab's first navigation, kept on its page), else `target`. A tab whose
    /// page is gone holds nothing.
    fn holdOf(target: *targets.Target) *targets.Target {
        if (target.type == .tab) return target.partner orelse target;
        return target;
    }

    /// Devtools thread: count, for each Browser's door, the sessions that
    /// will wait for a new worker (Target.setAutoAttach with
    /// waitForDebuggerOnStart and a filter that takes it) - a dedicated
    /// worker's per tab, through its page's sessions and its owner worker's;
    /// shared and service workers' through browser sessions. A worker reads
    /// them as its script is about to run (WorkerRelay `starting`; ruling
    /// cdpworker1-5, option a).
    pub fn updateWorkerHolds(self: *Server) void {
        for (self.contexts.items) |c| {
            if (c.disposed) continue;
            var tabs: std.ArrayList(worker_relay.WorkerDoor.TabWaiters) = .empty;
            defer tabs.deinit(self.allocator);
            var shared: u32 = 0;
            var service: u32 = 0;
            var origins: std.ArrayList([]const u8) = .empty;
            defer origins.deinit(self.allocator);
            for (self.sessions.items) |s| {
                if (!s.auto_attach.enabled or !s.auto_attach.wait_for_debugger) continue;
                switch (s.kind) {
                    .browser => if (s.target == null) {
                        if (s.auto_attach.filter.matches(.shared_worker)) shared += 1;
                        if (s.auto_attach.filter.matches(.service_worker)) service += 1;
                    },
                    .page, .worker => if (s.target) |t| {
                        if (t.context == c and s.auto_attach.filter.matches(.worker)) tabs.append(self.allocator, .{ .tab = t.tab, .count = 1 }) catch {};
                        // A page session waits for its origin's service
                        // workers too (pageHasOriginOf).
                        if (s.kind == .page and t.context == c and s.auto_attach.filter.matches(.service_worker)) {
                            if (worker_relay.originOf(t.url)) |o| origins.append(self.allocator, o) catch {};
                        }
                    },
                    .tab => {},
                }
            }
            c.door.setWaiters(tabs.items, shared, service, origins.items);
        }
    }

    fn freeSession(self: *Server, session: *targets.Session) void {
        self.releaseSession(session);
        self.destroySession(session);
    }

    /// What a detached session holds on its target and Browser goes - while
    /// its target still stands (detach runs before removeTarget frees it).
    fn releaseSession(self: *Server, session: *targets.Session) void {
        // A browser session's Fetch goes with it (F3c2c): its entry first,
        // then what it holds in every context's workers goes on as it was
        // (Chrome's interceptor Detach).
        if (session.kind == .browser and fetch_interception.browserEnabled(self.browser_fetch, session)) {
            // Door by door, so nothing is allocated here: the first call
            // removes the entry, each one lets go in its door's workers.
            fetch_interception.disableBrowser(self.browser_fetch, &.{}, &.{}, session);
            for (self.contexts.items) |c| fetch_interception.disableBrowser(self.browser_fetch, &[_]*worker_relay.WorkerDoor{c.door}, &[_]*BrowserSide{c.side}, session);
        }
        // A worker session's half detaches on its worker's thread, after the
        // session's own tasks (one channel); the task takes the devtools
        // thread's reference. What it holds goes on first, here: the
        // worker's thread may be waiting in a held importScripts (F3c2a).
        // Ended by its own command (`running`): what ends its link waits for
        // the command's answer (finishRunning).
        const halves_wait = session == self.running;
        if (session.worker) |half| {
            worker_fetch_observer.disable(half);
            if (halves_wait) self.running_halves.worker = half else worker_session.DetachTask.post(half);
        }
        session.worker = null;
        if (session.page) |page| {
            if (session.target) |t| {
                if (t.pending) |pending| {
                    // Its tab not made yet: its attach never went, and
                    // neither did anything it sent.
                    pending.forget(self.allocator, session);
                    if (halves_wait) self.running_halves.page = .{ .page = page, .side = null } else page.discard();
                } else {
                    // A detach lets go of what the session holds (Chrome's
                    // interceptor Detach): its patterns go first, so nothing
                    // more is held for it, then its dedicated workers' holds
                    // (F3c2b) and a blocking fetch's hold of its page here,
                    // as the thread that made it waits in it. Its end on the
                    // Browser's thread lets go of the rest.
                    fetch_interception.disablePage(t.context.side, page);
                    fetch_interception.release(t.context.side, page, .blocking);
                    // The context, and its side, stand until the server
                    // stops (freeContext): finishRunning may post it.
                    if (halves_wait) self.running_halves.page = .{ .page = page, .side = t.context.side } else browser_side.DetachTask.post(t.context.side, page);
                }
            } else if (halves_wait) {
                self.running_halves.page = .{ .page = page, .side = null };
            } else page.discard();
            session.page = null;
        }
    }

    /// `running`'s halves, let go after its command's answer.
    const RunningHalves = struct {
        /// A page half: discarded (`side` null: never attached) or detached
        /// on its Browser's thread.
        page: ?struct { page: *PageSession, side: ?*BrowserSide } = null,
        worker: ?*worker_session.WorkerSession = null,

        fn letGo(self: *RunningHalves) void {
            if (self.worker) |half| worker_session.DetachTask.post(half);
            if (self.page) |p| {
                if (p.side) |side| browser_side.DetachTask.post(side, p.page) else p.page.discard();
            }
            self.* = .{};
        }
    };

    /// The session's own memory and its link: it reads nothing of its
    /// target, which may be freed by now (`finishRunning`).
    fn destroySession(self: *Server, session: *targets.Session) void {
        // No connection keeps pointing at it (GH #423): a target's
        // connection was ended before (endTargetConnection), and a
        // connection's own end clears it too.
        if (session.implicit) if (self.connectionById(session.connection_id)) |c| {
            if (c.implicit_session == session) c.implicit_session = null;
        };
        session.link.end();
        session.link.release();
        // What it waited on for its crashed tab's reload: never answered
        // (Chrome 157: result-chrome-flat-detach.txt, -close.txt).
        session.crash_held.deinit(self.allocator);
        if (session.discover) |*f| f.deinit(self.allocator);
        session.auto_attach.filter.deinit(self.allocator);
        self.allocator.destroy(session);
    }

    pub fn findSession(self: *Server, connection_id: u32, id: []const u8) ?*targets.Session {
        for (self.sessions.items) |s| {
            if (s.connection_id == connection_id and !s.implicit and s.id.eql(id)) return s;
        }
        return null;
    }

    /// One of `target`'s waiting sessions has run: at zero, the tab's hold
    /// is released (life1's `release`, through the host's releaseTab).
    /// `target` may be the tab target: its waiting is its page's (`holdOf`),
    /// on runIfWaitingForDebugger and on detach alike.
    pub fn doneWaiting(self: *Server, target: *targets.Target, session_id: ids.Token) void {
        _ = self;
        const hold = holdOf(target);
        for (hold.waiting.items, 0..) |w, at| if (std.mem.eql(u8, &w.text, &session_id.text)) {
            _ = hold.waiting.swapRemove(at);
            break;
        };
        if (hold.waiting.items.len != 0 or !hold.held) return;
        hold.held = false;
        // A worker's hold is its script's start (worker_relay.zig); a
        // tab's, its first navigation.
        if (hold.relay) |relay| return relay.releaseHold();
        ReleaseTask.post(hold.context.side, hold.tab);
    }

    // ------------------------------------------------------------------
    // Connections
    // ------------------------------------------------------------------

    fn connectionById(self: *Server, id: u32) ?*Connection {
        for (self.connections.items) |c| if (c.id == id) return c;
        return null;
    }

    /// Any thread before the devtools thread starts, else the acceptor: a
    /// connection and its threads.
    fn openConnection(self: *Server, transport: Connection.Transport) !void {
        const connection = try Connection.create(self, transport);
        // The devtools thread lists it; until then it is the reader's.
        // A refused post drops the task, which shuts the connection and
        // releases the task's reference.
        if (!self.postTask(AddConnection, .{ .connection = connection.retain() })) {
            connection.release();
            return error.Stopping;
        }
        connection.startThreads() catch |err| {
            connection.shutdown();
            connection.release();
            return err;
        };
        connection.release();
    }

    /// Any thread: an in-process client's connection (Crane's MCP server,
    /// lane mcp1, design tmp/plans/mcp1-design.md 2.1): a browser session as
    /// a pipe's is, with no transport - the client sends through
    /// `LocalLink.send` and reads the connection's outbound itself. One
    /// implementation of each behaviour: the MCP tools speak CDP to the same
    /// handlers every client reaches.
    pub fn openLocal(self: *Server) !*LocalLink {
        const connection = try Connection.create(self, .local);
        const link = self.allocator.create(LocalLink) catch |err| {
            connection.release();
            return err;
        };
        // Listed open before the devtools thread can see it (`stop` refuses
        // to free the server under it), until `LocalLink.close`.
        self.noteLocalLink(connection.id) catch |err| {
            connection.release();
            self.allocator.destroy(link);
            return err;
        };
        // The link holds the creation's reference; the devtools thread's
        // list, the task's.
        link.* = .{ .connection = connection, .allocator = self.allocator };
        if (!self.postTask(AddConnection, .{ .connection = connection.retain() })) {
            // The refused task dropped its reference.
            self.forgetLocalLink(connection.id);
            connection.release();
            self.allocator.destroy(link);
            return error.Stopping;
        }
        return link;
    }

    fn noteLocalLink(self: *Server, id: u32) Allocator.Error!void {
        std.Io.Threaded.mutexLockUncancelable(&self.local_links_lock);
        defer std.Io.Threaded.mutexUnlock(&self.local_links_lock);
        try self.local_links.append(self.allocator, id);
    }

    fn forgetLocalLink(self: *Server, id: u32) void {
        std.Io.Threaded.mutexLockUncancelable(&self.local_links_lock);
        defer std.Io.Threaded.mutexUnlock(&self.local_links_lock);
        for (self.local_links.items, 0..) |open, i| if (open == id) {
            _ = self.local_links.swapRemove(i);
            return;
        };
    }

    fn acceptorMain(context: ?*anyopaque) callconv(.c) void {
        const self: *Server = @ptrCast(@alignCast(context.?));
        const listener = self.listener.?;
        const wake = self.accept_wake.?;
        while (!self.stopping.load(.acquire)) {
            _ = self.accept_waits.fetchAdd(1, .monotonic);
            // Null: the server's stop woke the wait.
            const stream = platform.devtoolsAccept(listener, wake) catch |err| {
                log.warn("devtools: accept failed: {t}", .{err});
                platform.sleepThread(accept_retry_ms * std.time.ns_per_ms);
                continue;
            } orelse continue;
            self.openConnection(.{ .socket = stream }) catch |err| {
                log.warn("devtools: a connection could not start: {t}", .{err});
            };
        }
    }

    /// Devtools thread: a connection ended. Its sessions detach, and the
    /// contexts it made with disposeOnDetach are disposed.
    fn connectionClosed(self: *Server, connection: *Connection) void {
        while (self.lastSessionWhere(connection.id, sessionOfConnection)) |s| self.detach(s, false);
        for (self.contexts.items) |c| {
            if (c.dispose_with == connection.id) self.disposeContext(c);
        }
        connection.implicit_session = null;
        connection.outbound.close();
        connection.shutdown();
        self.updatePopupHolds();
        for (self.connections.items, 0..) |c, at| if (c == connection) {
            _ = self.connections.orderedRemove(at);
            connection.release();
            break;
        };
        // Chrome: the pipe's end ends the browser (DevToolsPipeHandler's
        // read thread reaching EOF shuts it down).
        if (connection.transport == .pipe) self.requestClose();
    }

    // ------------------------------------------------------------------
    // HTTP, on the devtools thread
    // ------------------------------------------------------------------

    fn handleHttp(self: *Server, connection: *Connection, request: *const OwnedRequest) void {
        // devtools_http_handler.cc: refuse a Host that is not an IP or
        // localhost (500), before anything else.
        if (!http.hostIsSafe(request.host)) return self.respond(connection, 500, http.text_type, http.host_refused_message);
        const path = request.path;
        if (request.upgrade) return self.handleUpgrade(connection, request);
        if (eqlPath(path, "/json/version")) {
            const body = self.versionJson() catch return self.respond(connection, 500, http.text_type, "");
            defer self.allocator.free(body);
            return self.respond(connection, 200, http.json_type, body);
        }
        if (eqlPath(path, "/json") or eqlPath(path, "/json/list")) {
            const body = self.listJson(request.host) catch return self.respond(connection, 500, http.text_type, "");
            defer self.allocator.free(body);
            return self.respond(connection, 200, http.json_type, body);
        }
        if (eqlPath(path, "/json/protocol")) {
            const body = protocolJson(self.allocator) catch return self.respond(connection, 500, http.text_type, "");
            defer self.allocator.free(body);
            return self.respond(connection, 200, http.json_type, body);
        }
        // /json/new, /json/activate, /json/close: CDP part 2.
        self.respond(connection, 404, http.text_type, "Unknown command");
    }

    fn handleUpgrade(self: *Server, connection: *Connection, request: *const OwnedRequest) void {
        if (request.origin) |origin| if (!http.originAllowed(origin, self.options.allowed_origins)) {
            const message = http.originRefusedMessage(self.allocator, origin) catch return self.respond(connection, 403, http.text_type, "");
            defer self.allocator.free(message);
            return self.respond(connection, 403, http.text_type, message);
        };
        // RFC 6455 4.2.1: version 13 and a valid key, or 400 (4.2.2: a
        // Sec-WebSocket-Version header with the supported versions).
        const key = request.ws_key orelse return self.respond(connection, 400, http.text_type, "");
        if (!ws.validKey(key) or !std.mem.eql(u8, request.ws_version orelse "", "13")) return self.respond(connection, 400, http.text_type, "");

        const browser_prefix = "/devtools/browser/";
        const page_prefix = "/devtools/page/";
        var page_target: ?*targets.Target = null;
        if (std.mem.startsWith(u8, request.path, browser_prefix)) {
            if (!self.browser_id.eql(request.path[browser_prefix.len..])) return self.respond(connection, 404, http.text_type, "");
        } else if (std.mem.startsWith(u8, request.path, page_prefix)) {
            page_target = self.findTarget(request.path[page_prefix.len..]) orelse return self.respond(connection, 404, http.text_type, "");
            // A page, or a worker (/json/list names each one's socket, as
            // Chrome's: ruling cdpworker1-11).
            switch (page_target.?.type) {
                .page, .worker, .shared_worker, .service_worker => {},
                .browser, .tab => return self.respond(connection, 404, http.text_type, ""),
            }
        } else return self.respond(connection, 404, http.text_type, "");

        const accept = ws.handshakeResponse(self.allocator, key) catch return;
        connection.outbound.pushRaw(accept);
        connection.mode.store(.websocket, .release);
        if (page_target) |target| {
            self.attachImplicitPage(connection, target) catch {};
        } else {
            self.makeBrowserSession(connection) catch {};
        }
    }

    fn makeBrowserSession(self: *Server, connection: *Connection) !void {
        const link = try outbound.SessionLink.create(self.allocator, connection.outbound, "");
        errdefer link.release();
        const session = try self.allocator.create(targets.Session);
        errdefer self.allocator.destroy(session);
        session.* = .{ .id = self.freshToken(), .implicit = true, .kind = .browser, .connection_id = connection.id, .link = link, .server = self };
        try self.sessions.append(self.allocator, session);
        connection.implicit_session = session;
    }

    fn respond(self: *Server, connection: *Connection, status: u16, content_type: []const u8, body: []const u8) void {
        const bytes = http.response(self.allocator, status, content_type, body) catch return;
        connection.outbound.pushRaw(bytes);
        connection.outbound.finish();
    }

    /// /json/version (devtools_http_handler.cc kVersion fields).
    fn versionJson(self: *Server) ![]u8 {
        var url_buffer: [160]u8 = undefined;
        const Version = struct {
            Browser: []const u8,
            @"Protocol-Version": []const u8,
            @"User-Agent": []const u8,
            @"V8-Version": []const u8,
            webSocketDebuggerUrl: []const u8,
        };
        return std.json.Stringify.valueAlloc(self.allocator, Version{
            .Browser = self.options.product,
            .@"Protocol-Version" = protocol.protocol_version,
            .@"User-Agent" = self.options.user_agent,
            .@"V8-Version" = self.options.js_version,
            .webSocketDebuggerUrl = self.browserUrl(&url_buffer),
        }, .{ .whitespace = .indent_3 });
    }

    /// /json/list: the page targets (devtools_http_handler.cc
    /// SerializeDescriptor; its keys come in base::Value::Dict's sorted
    /// order). Both URLs name the host the request was sent to, as Chrome's
    /// do (its Host header; 127.0.0.1 and the port without one), and
    /// devtoolsFrontendUrl is Chrome's GetFrontendURLInternal with no
    /// bundled front end: kRemoteUrlPattern at the Chromium revision of the
    /// pinned protocol's Chrome (`frontend_revision`), so chrome://inspect
    /// and a browser open DevTools of that revision on this target. Crane
    /// writes the URL and never fetches it.
    fn listJson(self: *Server, request_host: ?[]const u8) ![]u8 {
        const Entry = struct {
            description: []const u8 = "",
            devtoolsFrontendUrl: []const u8,
            id: []const u8,
            parentId: ?[]const u8 = null,
            title: []const u8,
            type: []const u8,
            url: []const u8,
            webSocketDebuggerUrl: []const u8,
        };
        var host_buffer: [64]u8 = undefined;
        const host = if (request_host != null and request_host.?.len != 0) request_host.? else try std.fmt.bufPrint(&host_buffer, "127.0.0.1:{d}", .{self.port});
        var entries: std.ArrayList(Entry) = .empty;
        defer entries.deinit(self.allocator);
        var urls: std.ArrayList([]u8) = .empty;
        defer {
            for (urls.items) |u| self.allocator.free(u);
            urls.deinit(self.allocator);
        }
        for (self.target_list.items) |t| {
            // Pages and workers (Chrome 157 lists every worker kind, a
            // dedicated worker with its parentId: tmp/probes/cdpworker1/
            // result-chrome-3.txt; ruling cdpworker1-11). Chrome's front end
            // for a shared or service worker is worker_app.html.
            const app = switch (t.type) {
                .page, .worker => "inspector.html",
                .shared_worker, .service_worker => "worker_app.html",
                .browser, .tab => continue,
            };
            const ws_url = try std.fmt.allocPrint(self.allocator, "ws://{s}/devtools/page/{s}", .{ host, t.id.slice() });
            try urls.append(self.allocator, ws_url);
            // GetFrontendURLInternal: "<frontend>?ws=<host>/devtools/page/<id>".
            const frontend_url = try std.fmt.allocPrint(self.allocator, "https://chrome-devtools-frontend.appspot.com/serve_rev/@{s}/{s}?ws={s}/devtools/page/{s}", .{ frontend_revision, app, host, t.id.slice() });
            try urls.append(self.allocator, frontend_url);
            try entries.append(self.allocator, .{
                .devtoolsFrontendUrl = frontend_url,
                .id = t.id.slice(),
                .parentId = if (t.parent_id) |*p| p.slice() else null,
                .title = if (t.type == .page) (if (t.title.len != 0) t.title else t.display_url) else targets.shownTitle(t),
                .type = t.type.name(),
                .url = t.url,
                .webSocketDebuggerUrl = ws_url,
            });
        }
        return std.json.Stringify.valueAlloc(self.allocator, entries.items, .{ .whitespace = .indent_3, .emit_null_optional_fields = false });
    }

    // ------------------------------------------------------------------
    // Messages, on the devtools thread
    // ------------------------------------------------------------------

    fn handleMessage(self: *Server, connection: *Connection, raw: []const u8) void {
        var arena_state = std.heap.ArenaAllocator.init(self.allocator);
        defer arena_state.deinit();
        const arena = arena_state.allocator();
        const fallback_link = if (connection.implicit_session) |s| s.link else return;
        const parsed = json_rpc.parse(arena, raw) catch return;
        const command = switch (parsed) {
            .failure => |f| {
                const link = if (f.session_id.len != 0) (if (self.findSession(connection.id, f.session_id)) |s| s.link else fallback_link) else fallback_link;
                return dispatch.sendError(link, f.id, @backingInt(f.code), f.message, null);
            },
            .command => |c| c,
        };
        const session = if (command.session_id.len == 0)
            connection.implicit_session.?
        else
            self.findSession(connection.id, command.session_id) orelse {
                // DevToolsSession: "Session with given id not found."
                return dispatch.sendError(fallback_link, command.id, @backingInt(json_rpc.Code.session_not_found), "Session with given id not found.", null);
            };
        const dot = std.mem.indexOfScalar(u8, command.method, '.') orelse command.method.len;
        const domain = command.method[0..dot];
        // A page session's Memory.simulatePressureNotification too: Chrome's
        // MemoryHandler answers it in the browser process for a frame's
        // session as for the browser's (domains/memory.zig).
        // A page session's Storage cookie commands too: Chrome's
        // StorageHandler answers them in the browser process, for the
        // default browser context (domains/storage.zig).
        const devtools_side = std.mem.eql(u8, domain, "Target") or std.mem.eql(u8, domain, "Browser") or
            session.kind == .browser or session.kind == .tab or
            (session.kind == .page and (memory_domain.answeredOnDevtoolsThread(command.method) or storage_domain.answeredOnDevtoolsThread(command.method)));
        if (devtools_side) {
            // A command may end its own session (`running`).
            self.running = session;
            dispatch.dispatch(browser_target.Handlers, session, arena, &command);
            self.finishRunning(session);
            return;
        }
        // A worker session's message: to its worker's thread, through its
        // inspector channel. A worker that is ending takes none: its detach
        // follows, the message unanswered (Chrome drops what a closing
        // agent was sent).
        if (session.kind == .worker) {
            const half = session.worker orelse return;
            // Fetch on a shared or service worker's session: answered here,
            // as Chrome's browser-side FetchHandler answers it for every
            // target - a detach or a disable takes effect while the worker's
            // thread waits in a held request (F3c2a). A dedicated worker's
            // session has no Fetch domain: its worker answers "'Fetch.x'
            // wasn't found" (ruling cdpworker1-9, amended).
            if (std.mem.eql(u8, domain, "Fetch") and half.relay.kind != .dedicated) {
                return dispatch.dispatch(FetchWorkerHandlers, session, arena, &command);
            }
            _ = worker_session.MessageTask.post(half, raw);
            return;
        }
        // A crashed tab (GH #418, #420): its renderer is gone, and its
        // commands are answered as Chrome's browser answers them with no
        // renderer, or wait for the tab's reload (`handleCrashed`).
        if (session.kind == .page) if (session.target) |t| if (t.crashed) {
            if (self.handleCrashed(session, t, &command, raw)) return;
        };
        // Page.handleJavaScriptDialog: answered here, by completing the
        // dialog the Browser thread waits in - Chrome's browser process
        // answers it (content/browser/devtools/protocol/page_handler.cc
        // PageHandler::HandleJavaScriptDialog) while the renderer is blocked
        // on the dialog; the session's other messages wait for the dialog
        // to close (host_bridge.postSessionMessage queues them).
        if (std.mem.eql(u8, command.method, protocol.Page.handleJavaScriptDialog.method)) {
            return self.answerDialog(session, arena, &command);
        }
        // The Fetch commands that answer a held request: answered here, as
        // Chrome's browser-side FetchHandler answers them while the
        // renderer may be blocked in a synchronous fetch the request
        // belongs to (fetch_interception.zig).
        if (fetch_interception.isDevtoolsThreadCommand(command.method)) {
            return dispatch.dispatch(FetchDevtoolsHandlers, session, arena, &command);
        }
        // Fetch.disable: the session's blocking holds are let go here first
        // (the Browser thread may be waiting in one), and its dedicated
        // workers' holds (F3c2b: a worker's thread may wait in one while the
        // Browser's is busy); the message then disables the patterns on the
        // Browser thread, and lets go of what was held meanwhile.
        if (std.mem.eql(u8, command.method, protocol.Fetch.disable.method)) {
            if (session.page) |page| if (session.target) |t| {
                fetch_interception.release(t.context.side, page, .blocking);
                fetch_interception.letGoWorkerHolds(t.context.side, page);
            };
        }
        // Runtime.terminateExecution: answered here, as Chrome sends it on
        // the IO thread to a renderer whose script may never return; it
        // stops the tab's running script (domains/runtime.zig; GH #130).
        if (session.kind == .page and std.mem.eql(u8, command.method, protocol.Runtime.terminateExecution.method)) {
            if (session.target) |t| self.watchAbort(t.context, t.tab);
            return dispatch.dispatch(RuntimeDevtoolsHandlers, session, arena, &command);
        }
        // Page.navigate: a script of the tab's that holds the Browser's
        // thread past `navigate_hang_ms` is stopped, or the navigation would
        // wait behind it for good - every tab shares that thread
        // (`watchNavigate`; GH #130).
        if (session.kind == .page and std.mem.eql(u8, command.method, protocol.Page.navigate.method)) {
            if (session.target) |t| if (t.pending == null) self.watchNavigate(t);
        }
        // A page session's message: to its Browser's thread - or, its tab
        // not made yet, kept until it is (`Target.pending`).
        const page = session.page orelse return dispatch.sendError(session.link, command.id, @backingInt(json_rpc.Code.server_error), "Target is closing", null);
        const target = session.target.?;
        if (target.pending) |pending| {
            pending.queueMessage(self.allocator, session, raw) catch {
                dispatch.sendError(session.link, command.id, @backingInt(json_rpc.Code.internal_error), "Out of memory", null);
            };
            return;
        }
        // Its answer is awaited on the half's link: a crash of the page
        // leaves it waiting for the tab's reload, as Chrome's pending
        // messages wait (`rendererCrashed`; GH #420).
        _ = page.link.expect(command.id);
        // A navigation the browser starts goes between tasks (GH #220):
        // Chrome's browser process answers these without the renderer.
        const posted = if (startsNavigation(command.method))
            browser_side.MessageTask.postUrgent(target.context.side, page, raw)
        else
            browser_side.MessageTask.post(target.context.side, page, raw);
        posted catch {
            // The Browser crashed and this thread has not heard it yet: the
            // command waits with those in flight (its `crashed` event takes
            // it from the link).
            if (host_bridge.hostCrashed(target.context.host)) return;
            page.link.answered(command.id);
            dispatch.sendError(session.link, command.id, @backingInt(json_rpc.Code.server_error), "Target closed", null);
        };
    }

    /// Whether `method` starts a navigation that Chrome's browser process
    /// answers itself (content/browser/devtools/protocol/page_handler.cc:
    /// PageHandler::Navigate, Reload, NavigateToHistoryEntry).
    fn startsNavigation(method: []const u8) bool {
        return std.mem.eql(u8, method, protocol.Page.navigate.method) or
            std.mem.eql(u8, method, protocol.Page.reload.method) or
            std.mem.eql(u8, method, protocol.Page.navigateToHistoryEntry.method);
    }

    fn answerDialog(self: *Server, session: *targets.Session, arena: Allocator, command: *const json_rpc.Command) void {
        _ = self;
        const P = protocol.Page.handleJavaScriptDialog;
        const params = std.json.parseFromValueLeaky(P.Params, arena, command.params, .{ .ignore_unknown_fields = true }) catch |err| {
            return dispatch.sendError(session.link, command.id, @backingInt(json_rpc.Code.invalid_params), "Invalid parameters", @errorName(err));
        };
        // Chrome's PageHandler::HandleJavaScriptDialog answers InvalidParams
        // "No dialog is showing" (content/browser/devtools/protocol/
        // page_handler.cc; a crashed tab's too: result-chrome-flat-reload-
        // browser.txt).
        const target = session.target orelse return dispatch.sendError(session.link, command.id, @backingInt(json_rpc.Code.invalid_params), "No dialog is showing", null);
        const text = params.promptText orelse "";
        // The host's answer for the tab's open dialog (the DialogAnswer the
        // paused Browser thread waits on); before the host API has it, the
        // answer the dialog_opening event carried.
        const answered = host_bridge.answerUserPrompt(target.context.host, target.tab, params.accept, text) orelse blk: {
            const dialog = target.dialog orelse break :blk false;
            break :blk dialog.answer(dialog.context, params.accept, text);
        };
        target.dialog = null;
        if (!answered) return dispatch.sendError(session.link, command.id, @backingInt(json_rpc.Code.invalid_params), "No dialog is showing", null);
        const reply: dispatch.Reply(P) = .{ .link = session.link.retain(), .id = command.id };
        reply.ok(.{});
    }

    // ------------------------------------------------------------------
    // Events from the Browsers (BrowserSide's sink): any thread
    // ------------------------------------------------------------------

    fn postTargetEvent(context: *anyopaque, side: *BrowserSide, event: browser_side.TargetEvent) void {
        const self: *Server = @ptrCast(@alignCast(context));
        _ = self.postTask(TargetEventTask, .{ .side = side, .event = event });
    }

    fn handleTargetEvent(self: *Server, side: *BrowserSide, event: browser_side.TargetEvent) void {
        const context = self.contextOfSide(side) orelse return dropEvent(event);
        if (context.disposed) return dropEvent(event);
        switch (event) {
            .tab_created => |e| self.addTab(context, e.tab, e.opener, e.opened_by_page, false),
            .tab_destroyed => |e| if (self.pageTargetOf(context, e.tab)) |t| self.removeTarget(t, true),
            // A commit: the new document's URL, its title not known yet (the
            // URL stands for it, Chrome's fallback); a same-document
            // navigation keeps the title.
            .navigated => |e| if (self.pageTargetOf(context, e.navigable)) |page| {
                for ([_]?*targets.Target{ page, page.partner }) |maybe| {
                    const t = maybe orelse continue;
                    targets.setUrl(self.allocator, t, e.url) catch continue;
                    t.committed = true;
                    if (e.cross_document and t.title.len > 0) {
                        self.allocator.free(t.title);
                        t.title = &.{};
                    }
                    self.targetChanged(t);
                }
                if (e.cross_document) {
                    self.rematchServiceWorkers(page);
                    // Its sessions wait for its new origin's service workers.
                    self.updateWorkerHolds();
                }
            },
            // Only the page target carries the title (Chrome's tab target
            // reports ""). Target.getTargets and the next TargetInfo show
            // it; no targetInfoChanged tells it - Chrome 157 sends that
            // for a commit only, never for a parsed or script-set title
            // (tests/devtools/mcp1_target_title_test.zig).
            .title_changed => |e| if (self.pageTargetOf(context, e.tab)) |page| {
                if (!std.mem.eql(u8, page.title, e.title)) {
                    if (self.allocator.dupe(u8, e.title)) |title| {
                        self.allocator.free(page.title);
                        page.title = title;
                    } else |_| {}
                }
            },
            .dialog_opening => |e| if (self.pageTargetOf(context, e.tab)) |t| {
                t.dialog = e.answer;
            },
            .dialog_closed => |e| if (self.pageTargetOf(context, e.tab)) |t| {
                t.dialog = null;
            },
            .crashed => |keep| self.rendererCrashed(context, keep),
            .run_if_waiting => |e| if (self.pageTargetOf(context, e.tab)) |t| {
                for (self.sessions.items) |s| {
                    if (s.target == t and std.mem.eql(u8, s.id.slice(), std.mem.sliceTo(&e.session_id, 0)) and s.waiting) {
                        s.waiting = false;
                        self.doneWaiting(t, s.id);
                        break;
                    }
                }
            },
        }
    }

    /// An event no context takes: what it carries goes.
    fn dropEvent(event: browser_side.TargetEvent) void {
        switch (event) {
            .crashed => |keep| if (keep) |k| k.destroy(),
            else => {},
        }
    }

    /// The renderer `context` crashed (GH #418: its Browser's window agent
    /// was killed at its memory limit, and its thread ended it): each of its
    /// page targets is marked crashed, and - Chrome's order
    /// (content/browser/devtools/render_frame_devtools_agent_host.cc
    /// RenderFrameDevToolsAgentHost::RenderProcessExited, Chromium
    /// 461c62b66d, BSD-3: the design, not the code) - every session on it
    /// hears Inspector.targetCrashed (InspectorHandler::TargetCrashed: sent
    /// with or without Inspector.enable), then the discoverers hear
    /// Target.targetCrashed (TargetHandler::DevToolsAgentHostCrashed) with
    /// the status a POSIX renderer's OOM crash has, "crashed", and its
    /// errorCode, 5 - both as Chrome 157.0.8103.51 on macOS sends them for a
    /// page that exhausts its heap (tmp/oom418-probe result-chrome-promise.txt,
    /// [ruling oom418-1] R4). The targets stay listed, attached, until
    /// closed or reloaded (`reviveTab`); no detach and no targetDestroyed
    /// follow (the same probe).
    ///
    /// What each session sent the page and has no answer for - Chrome's
    /// DevToolsSession pending_messages_, which a dead renderer never
    /// answers - waits for the reload from now on, first in its
    /// `crash_held` (GH #420): its page half's link ended before the
    /// Browser's thread posted the crash (browser_side.zig), so the ids it
    /// still awaits are final.
    fn rendererCrashed(self: *Server, context: *targets.Context, keep: ?*browser_side.CrashKeep) void {
        defer if (keep) |k| k.destroy();
        if (context.crashed) return;
        context.crashed = true;
        // What the browser keeps of the renderer (GH #420): the cookies on
        // the renderer's record, each tab's history and window on its target.
        if (keep) |k| {
            context.crash_jar = k.jar;
            context.crash_jar_owned = k.jar_owned;
            k.jar = null;
            k.jar_owned = false;
        }
        for (self.target_list.items) |t| {
            if (t.context != context or t.type != .page or t.crashed) continue;
            t.crashed = true;
            if (keep) |k| if (k.tabOf(t.tab)) |kept| {
                t.crash_tab = kept.*;
                kept.entries = &.{};
                kept.history = null;
            };
            // A tab not made yet (Target.createTarget): it never will be on
            // this renderer. What its sessions queued for it waits like the
            // rest; their halves were never posted.
            if (t.pending) |pending| {
                t.pending = null;
                for (pending.queue.items) |q| {
                    const session = q.session orelse continue;
                    if (q.revive) |id| {
                        session.crash_held.append(self.allocator, id) catch {};
                    } else if (q.raw) |raw| {
                        if (self.messageId(raw)) |id| session.crash_held.append(self.allocator, id) catch {};
                    }
                }
                pending.destroy(self.allocator);
                for (self.sessions.items) |s| {
                    if (s.target != t) continue;
                    if (s.page) |page| page.discard();
                    s.page = null;
                }
            }
            for (self.sessions.items) |s| {
                if (s.target != t) continue;
                if (s.page) |page| page.link.takeExpected(self.allocator, &s.crash_held) catch {};
                s.emit(protocol.Inspector.targetCrashed, .{});
                s.crash_told = true;
            }
            for (self.sessions.items) |s| {
                const filter = s.discover orelse continue;
                if (filter.matches(t.type)) s.emit(protocol.Target.targetCrashed, .{ .targetId = t.id.slice(), .status = "crashed", .errorCode = 5 });
            }
        }
    }

    /// A command of a page session whose tab crashed (GH #420), answered as
    /// Chrome's browser answers it with no renderer behind the tab - raw-CDP
    /// probe, Chrome 157.0.8103.51, flat sessions and the page socket alike
    /// (wpt-results/lanes/crash420/evidence/probe/result-chrome-{flat,page}-
    /// reload.txt, result-chrome-flat-reload-browser.txt). True when it was
    /// answered or kept here; false for a command this thread answers for a
    /// live tab too, which `handleMessage` goes on to.
    fn handleCrashed(self: *Server, session: *targets.Session, target: *targets.Target, command: *const json_rpc.Command, raw: []const u8) bool {
        const method = command.method;
        // Page.reload and Page.navigate bring the tab back.
        if (std.mem.eql(u8, method, protocol.Page.reload.method) or std.mem.eql(u8, method, protocol.Page.navigate.method)) {
            self.reviveTab(session, target, command, raw);
            return true;
        }
        // Page.navigateToHistoryEntry too, to an entry other than the
        // current one: a traversal (result2-chrome-navhistory.txt). To the
        // current entry it is answered {} and the tab stays crashed
        // (result2-chrome-navcurrent.txt: no targetReloadedAfterCrash, its
        // later commands wait); an id the tab never had, InvalidParams
        // (`answerFromKept`).
        if (std.mem.eql(u8, method, protocol.Page.navigateToHistoryEntry.method)) {
            if (self.answerFromKept(session, target, command, raw)) return true;
            self.reviveTab(session, target, command, raw);
            return true;
        }
        // Inspector.enable tells the crash again, then is answered
        // (content/browser/devtools/protocol/inspector_handler.cc,
        // InspectorHandler::Enable: TargetCrashed() before Success()).
        if (std.mem.eql(u8, method, protocol.Inspector.enable.method)) {
            session.emit(protocol.Inspector.targetCrashed, .{});
            session.crash_told = true;
            const reply: dispatch.Reply(protocol.Inspector.enable) = .{ .link = session.link.retain(), .id = command.id };
            reply.ok(.{});
            return true;
        }
        // The dialog's answer and the Fetch commands that decide a held
        // request: this thread's, as for a live tab.
        if (std.mem.eql(u8, method, protocol.Page.handleJavaScriptDialog.method) or fetch_interception.isDevtoolsThreadCommand(method)) return false;
        if (held_commands.crashedAnswer(method)) |answer| {
            const reply: dispatch.Reply(protocol.Inspector.disable) = .{ .link = session.link.retain(), .id = command.id };
            switch (answer) {
                .empty => reply.okRaw("{}"),
                .result => |json| reply.okRaw(json),
                .failure => |f| {
                    reply.drop();
                    dispatch.sendError(session.link, command.id, f.code, f.message, null);
                },
                // Input.insertText: Chrome keeps it unanswered for good
                // (result-chrome-flat-reload-browser.txt).
                .never => reply.drop(),
            }
            return true;
        }
        // A command the browser hands the renderer, but whose handler
        // answers a crashed renderer's itself: EmulationHandler's device
        // metrics, "Unless the renderer has crashed" (content/browser/
        // devtools/protocol/emulation_handler.cc SetDeviceMetricsOverride,
        // ClearDeviceMetricsOverride: Response::Success() when
        // GetWebContents()->IsCrashed()).
        if (std.mem.eql(u8, method, protocol.Emulation.setDeviceMetricsOverride.method) or std.mem.eql(u8, method, protocol.Emulation.clearDeviceMetricsOverride.method)) {
            if (self.answerFromKept(session, target, command, raw)) return true;
        }
        if (held_commands.answeredInBrowser(method)) {
            // A command no page domain here takes: answered as for a live
            // tab.
            if (!dispatch.handles(page_domains.Handlers, method)) {
                dispatch.sendNotFound(session.link, command);
                return true;
            }
            // What the browser keeps (result2-chrome-state.txt, -history.txt,
            // -window.txt; result-chrome-flat-reload-browser.txt).
            if (self.answerFromKept(session, target, command, raw)) return true;
            // One the browser has nothing kept for: "Target crashed".
            dispatch.sendError(session.link, command.id, @backingInt(json_rpc.Code.server_error), "Target crashed", null);
            return true;
        }
        // Chrome's browser hands it to the renderer, and there is none: it
        // waits in the session's pending messages for the reload
        // (devtools_session.cc DevToolsSession::FallThrough), the commands
        // sent on the IO thread too (Runtime.terminateExecution,
        // Debugger.pause: result-chrome-flat-reload-browser.txt).
        session.crash_held.append(self.allocator, command.id) catch {
            dispatch.sendError(session.link, command.id, @backingInt(json_rpc.Code.internal_error), "Out of memory", null);
        };
        return true;
    }

    /// A crashed tab's command that Chrome's browser answers from what it
    /// keeps of the tab (GH #420): the session's state the crash carried
    /// (PageSession.carried - applied by the reload), the tab's history and
    /// the renderer's cookies (browser_side.CrashKeep). True when answered.
    fn answerFromKept(self: *Server, session: *targets.Session, target: *targets.Target, command: *const json_rpc.Command, raw: []const u8) bool {
        const method = command.method;
        const link = session.link;
        var arena_state = std.heap.ArenaAllocator.init(self.allocator);
        defer arena_state.deinit();
        const arena = arena_state.allocator();
        // The renderer's cookies, the browser context's.
        if (target.context.crash_jar) |jar| {
            if (network_domain.answerWithJar(link, jar, method, raw, self.allocator)) return true;
        } else if (std.mem.startsWith(u8, method, "Network.") and std.mem.endsWith(u8, method, "ookies")) {
            dispatch.sendError(link, command.id, @backingInt(json_rpc.Code.internal_error), "Internal error", null);
            return true;
        }
        const E = protocol.Emulation;
        const Pg = protocol.Page;
        const empty = struct {
            fn ok(l: *outbound.SessionLink, id: i64) void {
                const reply: dispatch.Reply(protocol.Inspector.disable) = .{ .link = l.retain(), .id = id };
                reply.okRaw("{}");
            }
        };
        // Page.close: the crashed tab closes (result2-chrome-window.txt:
        // {}, then its detach and targetDestroyed).
        if (std.mem.eql(u8, method, Pg.close.method)) {
            empty.ok(link, command.id);
            self.removeTarget(target, true);
            return true;
        }
        // The tab's history as the crashed Browser had it.
        if (std.mem.eql(u8, method, Pg.getNavigationHistory.method) or std.mem.eql(u8, method, Pg.resetNavigationHistory.method) or std.mem.eql(u8, method, Pg.navigateToHistoryEntry.method)) {
            const kept = if (target.crash_tab) |*k| k else return false;
            if (std.mem.eql(u8, method, Pg.getNavigationHistory.method)) {
                const entries = arena.alloc(Pg.NavigationEntry, kept.entries.len) catch return false;
                for (kept.entries, entries) |e, *out| out.* = .{ .id = @intCast(e.id), .url = e.url, .userTypedURL = e.user_typed_url, .title = e.title, .transitionType = @import("domains/page.zig").transitionTypeOf(e.transition) };
                const reply: dispatch.Reply(Pg.getNavigationHistory) = .{ .link = link.retain(), .id = command.id };
                reply.ok(.{ .currentIndex = @intCast(kept.current), .entries = entries });
                return true;
            }
            if (std.mem.eql(u8, method, Pg.resetNavigationHistory.method)) {
                // NavigationController::PruneAllButLastCommitted: the listed
                // entries and the saved history the revived tab takes.
                for (kept.entries, 0..) |e, i| if (i != kept.current) browser_side.CrashKeep.freeEntryOf(self.allocator, e);
                if (kept.entries.len > 0) {
                    kept.entries[0] = kept.entries[kept.current];
                    kept.entries = self.allocator.realloc(kept.entries, 1) catch kept.entries[0..1];
                    kept.current = 0;
                }
                if (kept.history) |*history| history.pruneToCurrent(self.allocator);
                empty.ok(link, command.id);
                return true;
            }
            const params = std.json.parseFromValueLeaky(Pg.navigateToHistoryEntry.Params, arena, command.params, .{ .ignore_unknown_fields = true }) catch return false;
            for (kept.entries, 0..) |e, i| if (@as(i64, @intCast(e.id)) == params.entryId) {
                // The current entry: Chrome's NavigateToExistingPendingEntry
                // drops it and answers success, the tab still crashed
                // (result2-chrome-navcurrent.txt). Another: the revive.
                if (i != kept.current) return false;
                empty.ok(link, command.id);
                return true;
            };
            dispatch.sendError(link, command.id, @backingInt(json_rpc.Code.invalid_params), "No entry with passed id", null);
            return true;
        }
        // The rest is the session's own state, kept on its page half.
        const page = session.page orelse return false;
        const carried = page.carried orelse return false;
        if (std.mem.eql(u8, method, E.setDeviceMetricsOverride.method)) {
            const params = std.json.parseFromValueLeaky(E.setDeviceMetricsOverride.Params, arena, command.params, .{ .ignore_unknown_fields = true }) catch |err| {
                dispatch.sendError(link, command.id, @backingInt(json_rpc.Code.invalid_params), "Invalid parameters", @errorName(err));
                return true;
            };
            if (emulation_domain.keepDeviceMetrics(&carried.Emulation, params)) |refusal| {
                dispatch.sendError(link, command.id, @backingInt(refusal.code), refusal.message, null);
                return true;
            }
            empty.ok(link, command.id);
            return true;
        }
        if (std.mem.eql(u8, method, E.clearDeviceMetricsOverride.method)) {
            emulation_domain.keepNoDeviceMetrics(&carried.Emulation);
            empty.ok(link, command.id);
            return true;
        }
        if (std.mem.eql(u8, method, E.setGeolocationOverride.method) or std.mem.eql(u8, method, E.clearGeolocationOverride.method)) {
            const params = if (std.mem.eql(u8, method, E.setGeolocationOverride.method)) std.json.parseFromValueLeaky(E.setGeolocationOverride.Params, arena, command.params, .{ .ignore_unknown_fields = true }) catch |err| {
                dispatch.sendError(link, command.id, @backingInt(json_rpc.Code.invalid_params), "Invalid parameters", @errorName(err));
                return true;
            } else null;
            emulation_domain.keepGeolocation(&carried.Emulation, params);
            empty.ok(link, command.id);
            return true;
        }
        if (std.mem.eql(u8, method, protocol.Security.setIgnoreCertificateErrors.method)) {
            const params = std.json.parseFromValueLeaky(protocol.Security.setIgnoreCertificateErrors.Params, arena, command.params, .{ .ignore_unknown_fields = true }) catch |err| {
                dispatch.sendError(link, command.id, @backingInt(json_rpc.Code.invalid_params), "Invalid parameters", @errorName(err));
                return true;
            };
            carried.Security.ignore = params.ignore;
            empty.ok(link, command.id);
            return true;
        }
        if (std.mem.eql(u8, method, protocol.Fetch.enable.method) or std.mem.eql(u8, method, protocol.Fetch.disable.method)) {
            const enabling = std.mem.eql(u8, method, protocol.Fetch.enable.method);
            const patterns: ?[]fetch_domain.Pattern = if (enabling) blk: {
                const params = std.json.parseFromValueLeaky(protocol.Fetch.enable.Params, arena, command.params, .{ .ignore_unknown_fields = true }) catch |err| {
                    dispatch.sendError(link, command.id, @backingInt(json_rpc.Code.invalid_params), "Invalid parameters", @errorName(err));
                    return true;
                };
                if (fetch_domain.refusesEnable(params)) |message| {
                    dispatch.sendError(link, command.id, @backingInt(json_rpc.Code.invalid_params), message, null);
                    return true;
                }
                break :blk fetch_domain.parsePatterns(self.allocator, params.patterns) catch return false;
            } else null;
            fetch_domain.freeCarry(self.allocator, &carried.Fetch);
            if (patterns) |p| carried.Fetch = .{ .patterns = p, .handle_auth = handleAuthOf(arena, command) };
            empty.ok(link, command.id);
            return true;
        }
        return false;
    }

    fn handleAuthOf(arena: Allocator, command: *const json_rpc.Command) bool {
        const params = std.json.parseFromValueLeaky(protocol.Fetch.enable.Params, arena, command.params, .{ .ignore_unknown_fields = true }) catch return false;
        return params.handleAuthRequests orelse false;
    }

    /// Page.reload or Page.navigate on a crashed tab (GH #420): its tab is
    /// made again on a live renderer, as Chrome brings a crashed frame back
    /// on a new renderer process - Chromium 461c62b66d, BSD-3, the algorithm
    /// reproduced, not the code: page_handler.cc PageHandler::Reload handles
    /// a crashed frame's reload in the browser (the frame must be replaced),
    /// and once the new frame is live render_frame_devtools_agent_host.cc
    /// RenderFrameDevToolsAgentHost::UpdateFrameAlive answers every
    /// session's pending messages -32000 "Target crashed" (devtools_session.cc
    /// DevToolsSession::ClearPendingMessages(did_crash)) and has each
    /// InspectorHandler that told the crash tell the reload
    /// (inspector_handler.cc TargetReloadedAfterCrash) - before the reload's
    /// own events and answer (result-chrome-{flat,page}-reload.txt,
    /// -navigate.txt). The tab keeps its target, frame and session ids: it
    /// is made again with its old id on its renderer - revived first if it
    /// is still the crashed one (`reviveRenderer`) - whose token makes the
    /// same frame ids, and every session's page half attaches to it.
    fn reviveTab(self: *Server, session: *targets.Session, target: *targets.Target, command: *const json_rpc.Command, raw: []const u8) void {
        const context = target.context;
        if (context.crashed) self.reviveRenderer(context) catch |err| {
            log.warn("devtools: a crashed tab's renderer did not start again: {t}", .{err});
            return dispatch.sendError(session.link, command.id, @backingInt(json_rpc.Code.server_error), "Target crashed", null);
        };
        const pending = self.allocator.create(targets.PendingTab) catch {
            return dispatch.sendError(session.link, command.id, @backingInt(json_rpc.Code.internal_error), "Out of memory", null);
        };
        pending.* = .{};
        // ClearPendingMessages(did_crash): each session in the order it
        // attached, its commands in the order they came.
        for (self.sessions.items) |s| {
            if (s.target != target) continue;
            for (s.crash_held.items) |id| dispatch.sendError(s.link, id, @backingInt(json_rpc.Code.server_error), "Target crashed", null);
            s.crash_held.clearAndFree(self.allocator);
        }
        for (self.sessions.items) |s| {
            if (s.target != target or !s.crash_told) continue;
            s.crash_told = false;
            s.emit(protocol.Inspector.targetReloadedAfterCrash, .{});
        }
        target.crashed = false;
        target.pending = pending;
        // The history the browser kept goes to the new tab (B3).
        var history: ?host_bridge.Browser.SavedHistory = null;
        if (target.crash_tab) |*kept| {
            history = kept.history;
            kept.history = null;
            browser_side.CrashKeep.freeTab(self.allocator, kept.*);
        }
        target.crash_tab = null;
        // Every session's page half attaches to the new tab, in the order the
        // sessions attached. A session attached when the tab crashed goes on
        // in its old half, ended with the crashed Browser - whose thread is
        // done with it (reviveRenderer waited for its end, now or when
        // another tab of it was reloaded) - with what it carried of its
        // state (PageSession.carried: applied as it attaches); one attached
        // since gets a new half.
        for (self.sessions.items) |s| {
            if (s.target != target) continue;
            const half = if (s.page) |old| blk: {
                const link = self.halfLink(s) catch {
                    old.discard();
                    s.page = null;
                    continue;
                };
                defer link.release();
                old.renew(link);
                break :blk old;
            } else self.pageHalf(s, target) catch continue;
            s.page = null;
            pending.queueAttach(self.allocator, s) catch {
                half.discard();
                continue;
            };
            s.page = half;
        }
        const reload = std.mem.eql(u8, command.method, protocol.Page.reload.method);
        const queued = if (reload) pending.queueRevive(self.allocator, session, command.id, history != null) else pending.queueMessage(self.allocator, session, raw);
        queued catch dispatch.sendError(session.link, command.id, @backingInt(json_rpc.Code.internal_error), "Out of memory", null);
        // The tab, with the crashed tab's session history - which Chrome's
        // NavigationController keeps past its renderer
        // (result2-chrome-history.txt, -keys.txt, -navnav.txt,
        // -navhistory.txt) - in place of its initial entry, navigating
        // nowhere until its sessions have attached: then the revive
        // reloads its current entry (ReviveReloadTask), or the queued
        // Page.navigate or Page.navigateToHistoryEntry runs as on a live
        // tab. With no history kept, a reload loads the crashed tab's URL
        // anew, held before its fetch until the revive lets it go.
        const made = if (history) |h|
            browser_target.reviveTab(self, context, h, if (reload) .afresh else .kept, target.tab)
        else
            browser_target.makeTab(self, context, if (reload) target.url else null, false, reload, target.tab);
        made catch {
            // Its renderer went again: the tab is crashed once more, and
            // what was queued waits for the next reload.
            log.warn("devtools: a crashed tab's new renderer took no tab", .{});
        };
    }

    /// The crashed renderer `context` is replaced in place (GH #420): its
    /// record keeps its id, its group, its door - installed on the Profile's
    /// scope - and its token, so every target, frame and session id of it
    /// stays, and gets a new Browser on a thread of its own, made as the
    /// context's renderers are (`startRenderer`: its Profile and proxy; a
    /// context with no Profile as its first was: the default one with the
    /// embedder's configuration, a Target.createBrowserContext one off the
    /// record). Chrome starts a new renderer process for a crashed frame the
    /// same way: the tab's agent host and its sessions stay
    /// (render_frame_devtools_agent_host.cc). The crashed Browser's end is
    /// waited for first, whole - its thread is then done with every page
    /// half of it, and what it held is let go (a profile directory's lock);
    /// a host the server made is stopped, and the embedder's own stays the
    /// embedder's to stop. Used by a crashed tab's reload (`reviveTab`) and
    /// by a new tab of a context limited to one renderer (`placeTab`) - and
    /// for a renderer that ended with its last tab (`retireIfUnused`, GH
    /// #196), by its context's next tab (`placeTab`), the same way: its
    /// Browser ended on its thread already, its host kept until now.
    fn reviveRenderer(self: *Server, context: *targets.Context) !void {
        invariant.assert(context.crashed or context.retired, @src());
        host_bridge.waitBrowserEnded(context.host);
        const group = context.group();
        var config = self.options.context_config;
        if (group.profile) |profile| {
            config.profile_dir = null;
            config.profile = profile;
        } else if (group != self.default_context) {
            // Target.createBrowserContext's: off the record.
            config.profile_dir = null;
            config.profile = null;
        }
        var rules: ?ProxyRules = null;
        defer if (rules) |*r| r.deinit();
        if (group.proxy_server) |proxy| {
            rules = try ProxyRules.parse(self.allocator, proxy, group.proxy_bypass orelse "");
            config.proxy = .{ .rules = &rules.? };
        }
        const host = try host_bridge.BrowserHost.start(self.allocator, config);
        const CloseFirstPage = struct {
            fn run(_: ?*anyopaque, b: *host_bridge.Browser) void {
                const first = b.hostTraversableId() orelse return;
                b.closeTab(first, .{}) catch |err| log.warn("devtools: a revived renderer's first page did not close: {t}", .{err});
            }
        };
        host.call(null, CloseFirstPage.run) catch {};
        const side = BrowserSide.create(self.allocator, host, context.side.token, context.id.text, .{ .context = self, .post = postTargetEvent }) catch |err| {
            host.stop();
            return err;
        };
        side.worker_door = context.door.retain();
        const old_side = context.side;
        const old_host = context.host;
        const old_owned = context.owned;
        context.side = side;
        context.host = host;
        context.owned = true;
        context.crashed = false;
        context.retired = false;
        if (old_owned) old_host.stop();
        old_side.release();
        browser_side.InstallTask.post(side) catch |err| log.warn("devtools: the revived Browser did not take the remote end's listener: {t}", .{err});
        // The crashed Browser's own cookies go on in the new one, as Chrome's
        // stay in its browser context across a renderer's crash (a Profile's
        // jar is the new Browser's already).
        const jar = context.crash_jar;
        const jar_owned = context.crash_jar_owned;
        context.crash_jar = null;
        context.crash_jar_owned = false;
        if (jar_owned) if (jar) |kept| browser_side.JarTask.post(side, kept);
        if (self.insecure_certs) |ignore| @import("domains/security.zig").InsecureCertsTask.post(side, ignore);
        self.updatePopupHolds();
        self.updateWorkerHolds();
    }

    // ------------------------------------------------------------------
    // Workers (worker_relay.zig): any thread posts, the devtools thread runs
    // ------------------------------------------------------------------

    fn postWorkerEvent(context: *anyopaque, event: worker_relay.WorkerEvent) void {
        const self: *Server = @ptrCast(@alignCast(context));
        _ = self.postTask(WorkerEventTask, .{ .event = event });
    }

    /// The worker target whose relay is `relay`, or null (its context went).
    pub fn workerTargetOf(self: *Server, relay: *worker_relay.WorkerRelay) ?*targets.Target {
        for (self.target_list.items) |t| if (t.relay == relay) return t;
        return null;
    }

    /// The event, handled: each arm lets go of what the event carries.
    fn handleWorkerEvent(self: *Server, event: worker_relay.WorkerEvent) void {
        switch (event) {
            .created => |relay| {
                const context = self.contextOfDoor(relay.door) orelse return relay.release();
                if (context.disposed) return relay.release();
                self.addWorker(context, relay);
            },
            .started => |e| {
                defer e.relay.release();
                defer e.relay.allocator.free(e.url);
                const target = self.workerTargetOf(e.relay) orelse {
                    // Its context went: no session will take the hold.
                    if (e.held) e.relay.releaseHold();
                    return;
                };
                self.workerStarted(target, e.url, e.held);
            },
            .run_if_waiting => |e| {
                defer e.relay.release();
                const target = self.workerTargetOf(e.relay) orelse return;
                for (self.sessions.items) |s| {
                    if (s.target == target and s.id.eql(&e.session_id) and s.waiting) {
                        s.waiting = false;
                        self.doneWaiting(target, s.id);
                        break;
                    }
                }
            },
            .destroyed => |relay| {
                defer relay.release();
                const target = self.workerTargetOf(relay) orelse return;
                // Target.closeTarget ended it: every session this thread
                // reported attached hears Inspector.targetCrashed - one
                // whose attach the worker never ran too (F3a 16b). Chrome's
                // browser side tells each session of the agent host as the
                // worker goes (content/browser/devtools/
                // shared_worker_devtools_agent_host.cc,
                // SharedWorkerDevToolsAgentHost::WorkerDestroyed ->
                // InspectorHandler::TargetCrashed; Chromium 157.0.8103.78,
                // BSD-3: the design, not the code; result-chrome-1.txt).
                // The worker wrote its answers before it posted this event,
                // so they come first.
                if (relay.closed_by_devtools.load(.acquire)) {
                    for (self.sessions.items) |s| {
                        if (s.target == target) s.emit(protocol.Inspector.targetCrashed, .{});
                    }
                }
                // Chrome's order: its sessions' detachedFromTarget, then its
                // targetDestroyed (TargetHandler::DevToolsAgentHostDestroyed).
                self.removeTarget(target, false);
            },
        }
    }

    /// A worker's thread started: its target, which takes the event's relay
    /// reference, and Target.targetCreated for the discoverers - Chrome 157
    /// (raw-CDP probe, tmp/probes/mcp4-workers/result-3.txt): a dedicated
    /// worker with no URL and no title yet (its script is fetched next), a
    /// shared worker with its URL and the title "", a service worker with
    /// its URL and the title "Service Worker <url>"
    /// (ServiceWorkerDevToolsAgentHost::GetTitle).
    fn addWorker(self: *Server, context: *targets.Context, relay: *worker_relay.WorkerRelay) void {
        const target = self.allocator.create(targets.Target) catch return relay.release();
        const url = switch (relay.kind) {
            .dedicated => self.allocator.alloc(u8, 0),
            .shared, .service => self.allocator.dupe(u8, relay.script_url),
        } catch {
            self.allocator.destroy(target);
            return relay.release();
        };
        const title = switch (relay.kind) {
            .service => std.fmt.allocPrint(self.allocator, "Service Worker {s}", .{url}),
            .dedicated, .shared => self.allocator.alloc(u8, 0),
        } catch {
            self.allocator.free(url);
            self.allocator.destroy(target);
            return relay.release();
        };
        target.* = .{
            // The id its relay made as it opened (its first request may pause
            // before this: worker_relay.zig doorOpen).
            .id = relay.target_id orelse self.freshToken(),
            .type = switch (relay.kind) {
                .dedicated => .worker,
                .shared => .shared_worker,
                .service => .service_worker,
            },
            .context = context,
            .tab = relay.tab,
            .url = url,
            .title = title,
            .window_id = 0,
            .relay = relay,
            .parent_target = if (relay.parent != 0) self.workerTargetById(context, relay.parent) else null,
        };
        // A dedicated worker's parent: its owner worker, else its page; its
        // parent frame the one that made the first worker of its chain
        // (Chrome 157: result-chrome-1.txt; ruling cdpworker1-10).
        if (relay.kind == .dedicated) {
            if (target.parent_target) |owner| {
                target.parent_id = owner.id;
            } else if (self.pageTargetOf(context, relay.tab)) |page| {
                target.parent_id = page.id;
            }
            if (relay.frame != 0) target.parent_frame_id = ids.frameId(context.side.token, relay.frame);
        }
        self.target_list.append(self.allocator, target) catch {
            self.freeTarget(target);
            return;
        };
        for (self.sessions.items) |s| {
            const filter = s.discover orelse continue;
            if (filter.matches(target.type)) s.emit(protocol.Target.targetCreated, .{ .targetInfo = targets.targetInfo(target) });
        }
    }

    /// The worker target of `context` whose relay's id is `id`.
    fn workerTargetById(self: *Server, context: *targets.Context, id: u64) ?*targets.Target {
        for (self.target_list.items) |t| {
            const relay = t.relay orelse continue;
            if (t.context == context and relay.id == id) return t;
        }
        return null;
    }

    /// A worker's script is about to run at `url`: the target has its URL
    /// (a dedicated worker's is its title too), and the sessions that
    /// auto-attach take it - waiting when they asked to and the worker is
    /// held. A hold no session took is released at once.
    fn workerStarted(self: *Server, target: *targets.Target, url: []const u8, held: bool) void {
        target.started = true;
        targets.setUrl(self.allocator, target, url) catch {};
        if (target.type == .worker) {
            if (self.allocator.dupe(u8, target.url)) |title| {
                self.allocator.free(target.title);
                target.title = title;
            } else |_| {}
        }
        target.held = held;
        var i: usize = 0;
        while (i < self.sessions.items.len) : (i += 1) {
            const s = self.sessions.items[i];
            if (!autoAttachesWorker(s, target)) continue;
            if (alreadyAttachedBy(self, s, target)) continue;
            _ = self.attach(s, target, s.auto_attach.wait_for_debugger) catch continue;
        }
        if (target.held and target.waiting.items.len == 0) {
            target.held = false;
            if (target.relay) |relay| relay.releaseHold();
        }
    }

    /// Whether session `s` auto-attaches the worker `target` (Chrome's
    /// auto-attachers): a dedicated worker on its page's sessions - a nested
    /// one on its owner worker's - and shared and service workers on browser
    /// sessions; each with Target.setAutoAttach on and a filter that takes
    /// the worker's type.
    pub fn autoAttachesWorker(s: *targets.Session, target: *targets.Target) bool {
        if (!s.auto_attach.enabled or !s.auto_attach.filter.matches(target.type)) return false;
        return switch (target.type) {
            .worker => if (target.parent_target) |owner|
                s.kind == .worker and s.target == owner
            else
                s.kind == .page and s.target != null and s.target.?.context == target.context and s.target.?.tab == target.tab,
            .shared_worker => s.kind == .browser and s.target == null,
            .service_worker => (s.kind == .browser and s.target == null) or pageHasOriginOf(s, target),
            else => false,
        };
    }

    /// Whether `s` is a page session whose page has the service worker
    /// `target`'s scope's origin: Chromium's FrameAutoAttacher attaches a
    /// page's sessions to the service workers whose scope's origin is that
    /// of one of the page's frame URLs (content/browser/devtools/
    /// frame_auto_attacher.cc GetMatchingServiceWorkers, Chromium
    /// 157.0.8103.78, BSD-3: the rule reproduced; probe tmp/probes/
    /// cdpworker1/result-chrome-3.txt). Stated deviation (ruling
    /// cdpworker1-14, queue 153): the devtools thread knows a page's
    /// top-level URL only, so a same-origin iframe of another-origin page
    /// does not count.
    fn pageHasOriginOf(s: *targets.Session, target: *targets.Target) bool {
        if (s.kind != .page) return false;
        const page = s.target orelse return false;
        if (page.context != target.context) return false;
        const relay = target.relay orelse return false;
        const worker_origin = relay.origin() orelse return false;
        const page_origin = worker_relay.originOf(page.url) orelse return false;
        return std.mem.eql(u8, worker_origin, page_origin);
    }

    /// After `page` committed a document (Chromium's FrameAutoAttacher::
    /// ReattachServiceWorkers from DidFinishNavigation; ruling
    /// cdpworker1-16): each of its auto-attaching sessions takes the running
    /// service workers of its new origin - not waiting, as Chrome reports
    /// them - and lets go of those of another.
    fn rematchServiceWorkers(self: *Server, page: *targets.Target) void {
        const Change = struct { session: *targets.Session, target: *targets.Target, attach: bool, child: ?*targets.Session };
        var changes: std.ArrayList(Change) = .empty;
        defer changes.deinit(self.allocator);
        for (self.sessions.items) |s| {
            if (s.kind != .page or s.target != page or !s.auto_attach.enabled) continue;
            for (self.target_list.items) |t| {
                if (t.type != .service_worker or !t.started) continue;
                const child = self.childSessionOn(s, t);
                const matches = autoAttachesWorker(s, t);
                if (matches and child == null) changes.append(self.allocator, .{ .session = s, .target = t, .attach = true, .child = null }) catch return;
                if (!matches and child != null) changes.append(self.allocator, .{ .session = s, .target = t, .attach = false, .child = child }) catch return;
            }
        }
        for (changes.items) |c| {
            if (c.attach) {
                _ = self.attach(c.session, c.target, false) catch continue;
            } else if (c.child) |child| self.detach(child, true);
        }
    }

    /// The session `parent` attached to `target`, if any.
    fn childSessionOn(self: *Server, parent: *targets.Session, target: *targets.Target) ?*targets.Session {
        for (self.sessions.items) |s| if (s.parent == parent and s.target == target) return s;
        return null;
    }

    pub fn alreadyAttachedBy(self: *Server, parent: *targets.Session, target: *targets.Target) bool {
        for (self.sessions.items) |s| if (s.parent == parent and s.target == target) return true;
        return false;
    }
};

fn eqlPath(path: []const u8, wanted: []const u8) bool {
    return std.mem.eql(u8, std.mem.trimEnd(u8, path, "/"), wanted);
}

/// /json/protocol: both pinned files' domains in one object, as Chrome
/// serves its compiled-in copy. OWNED by the caller.
pub fn protocolJson(allocator: Allocator) ![]u8 {
    const browser_text = @embedFile("browser_protocol.json");
    const js_text = @embedFile("js_protocol.json");
    // browser_protocol.json is {"version": ..., "domains": [ ... ]}: splice
    // js_protocol.json's domains in before its last "]".
    const browser_end = std.mem.lastIndexOfScalar(u8, browser_text, ']') orelse return error.InvalidProtocol;
    const js_start = (std.mem.indexOf(u8, js_text, "\"domains\"") orelse return error.InvalidProtocol);
    const js_open = std.mem.indexOfScalarPos(u8, js_text, js_start, '[') orelse return error.InvalidProtocol;
    const js_close = std.mem.lastIndexOfScalar(u8, js_text, ']') orelse return error.InvalidProtocol;
    return std.mem.concat(allocator, u8, &.{
        browser_text[0..browser_end],
        ",",
        js_text[js_open + 1 .. js_close],
        browser_text[browser_end..],
    });
}

// ============================================================================
// Tasks on the devtools thread
// ============================================================================

const StopTask = struct {
    fn run(_: *StopTask, server: *Server) void {
        // The pages of every Browser the server made end first (`endPages`):
        // nothing below then waits on one of them.
        server.endOwnedPages();
        // Every connection closes; every session detaches; every Browser the
        // server made stops; the default Browser loses its listener.
        while (server.connections.items.len > 0) {
            closeConnectionForStop(server, server.connections.items[server.connections.items.len - 1]);
        }
        for (server.contexts.items) |c| {
            c.door.close();
            if (!c.disposed) {
                c.disposed = true;
                browser_side.uninstallAndWaitAborting(c.side, stopAbortAfterMs(c));
                if (c.owned) c.host.stop();
            }
        }
        server.devtools_done.store(1, .release);
    }
};

/// `Server.endPages` on the devtools thread.
const EndPagesTask = struct {
    fn run(_: *EndPagesTask, server: *Server) void {
        server.endOwnedPages();
    }
};

const AddConnection = struct {
    connection: *Connection,

    fn run(self: *AddConnection, server: *Server) void {
        // After StopTask (a connection accepted while the server stopped,
        // its task behind StopTask in the same batch): no StopTask will
        // close it, so it is closed now, as a dropped task's.
        if (server.devtools_done.load(.acquire) != 0) return self.drop(server.allocator);
        server.connections.append(server.allocator, self.connection) catch {
            self.drop(server.allocator);
            return;
        };
        // A pipe's and an in-process client's connection is a browser
        // session at once (no HTTP, no upgrade).
        if (self.connection.transport == .pipe or self.connection.transport == .local) {
            self.connection.mode.store(.pipe, .release);
            server.makeBrowserSession(self.connection) catch {};
        }
    }

    pub fn drop(self: *AddConnection, allocator: Allocator) void {
        _ = allocator;
        // Its writer waits on the outbound, its reader on the transport:
        // both end.
        self.connection.outbound.close();
        self.connection.shutdown();
        self.connection.release();
    }
};

const HttpTask = struct {
    connection: *Connection,
    request: OwnedRequest,

    fn run(self: *HttpTask, server: *Server) void {
        defer self.drop(server.allocator);
        server.handleHttp(self.connection, &self.request);
    }

    pub fn drop(self: *HttpTask, allocator: Allocator) void {
        self.request.deinit(allocator);
        self.connection.release();
    }
};

const MessageTask = struct {
    connection: *Connection,
    text: []u8,

    fn run(self: *MessageTask, server: *Server) void {
        defer self.drop(server.allocator);
        server.handleMessage(self.connection, self.text);
    }

    pub fn drop(self: *MessageTask, allocator: Allocator) void {
        allocator.free(self.text);
        self.connection.release();
    }
};

const ClosedTask = struct {
    connection: *Connection,

    fn run(self: *ClosedTask, server: *Server) void {
        defer self.connection.release();
        for (server.connections.items) |c| if (c == self.connection) {
            server.connectionClosed(self.connection);
            return;
        };
    }

    pub fn drop(self: *ClosedTask, allocator: Allocator) void {
        _ = allocator;
        self.connection.release();
    }
};

const TargetEventTask = struct {
    side: *BrowserSide,
    event: browser_side.TargetEvent,

    fn run(self: *TargetEventTask, server: *Server) void {
        defer self.drop(server.allocator);
        server.handleTargetEvent(self.side, self.event);
    }

    pub fn drop(self: *TargetEventTask, allocator: Allocator) void {
        switch (self.event) {
            .navigated => |e| allocator.free(e.url),
            .title_changed => |e| allocator.free(e.title),
            else => {},
        }
    }
};

/// A Browser's worker's news (worker_relay.zig), on the devtools thread.
const WorkerEventTask = struct {
    event: worker_relay.WorkerEvent,

    fn run(self: *WorkerEventTask, server: *Server) void {
        server.handleWorkerEvent(self.event);
    }

    /// Not handled (the inbox closed): a hold no session took is released.
    pub fn drop(self: *WorkerEventTask, allocator: Allocator) void {
        self.event.drop(allocator);
    }
};

/// Release a held tab on its Browser's thread.
const ReleaseTask = struct {
    side: *BrowserSide,
    tab: host_bridge.TabId,

    fn post(side: *BrowserSide, tab: host_bridge.TabId) void {
        const task = side.allocator.create(ReleaseTask) catch return;
        task.* = .{ .side = side.retain(), .tab = tab };
        _ = side.host.post(task, run, drop);
    }

    fn run(context: ?*anyopaque, b: *host_bridge.Browser) void {
        const task: *ReleaseTask = @ptrCast(@alignCast(context.?));
        // Its side is held until here (BrowserSide.retain; GH #199).
        const side = task.side;
        const tab = task.tab;
        side.allocator.destroy(task);
        defer side.release();
        host_bridge.releaseTab(b, tab);
    }

    fn drop(context: ?*anyopaque) void {
        const task: *ReleaseTask = @ptrCast(@alignCast(context.?));
        const side = task.side;
        side.allocator.destroy(task);
        side.release();
    }
};

/// A connection's end for the server's own stop: as `connectionClosed`,
/// without the pipe's close request, and with what is queued still written.
fn closeConnectionForStop(server: *Server, connection: *Connection) void {
    while (server.lastSessionWhere(connection.id, Server.sessionOfConnection)) |s| server.detach(s, false);
    connection.implicit_session = null;
    // The writer writes what is queued (a Browser.close reply) and then
    // shuts the connection, which ends the reader.
    connection.outbound.finish();
    for (server.connections.items, 0..) |c, at| if (c == connection) {
        _ = server.connections.orderedRemove(at);
        connection.release();
        break;
    };
}

/// What the devtools thread needs of a request (OWNED copies).
const OwnedRequest = struct {
    path: []u8,
    host: ?[]u8,
    origin: ?[]u8,
    upgrade: bool,
    ws_key: ?[]u8,
    ws_version: ?[]u8,

    fn from(allocator: Allocator, request: *const http.Request) Allocator.Error!OwnedRequest {
        var owned: OwnedRequest = .{ .path = &.{}, .host = null, .origin = null, .upgrade = request.isWebSocketUpgrade(), .ws_key = null, .ws_version = null };
        errdefer owned.deinit(allocator);
        owned.path = try allocator.dupe(u8, request.path());
        if (request.header("host")) |v| owned.host = try allocator.dupe(u8, v);
        if (request.header("origin")) |v| owned.origin = try allocator.dupe(u8, v);
        if (request.header("sec-websocket-key")) |v| owned.ws_key = try allocator.dupe(u8, v);
        if (request.header("sec-websocket-version")) |v| owned.ws_version = try allocator.dupe(u8, v);
        return owned;
    }

    fn deinit(self: *OwnedRequest, allocator: Allocator) void {
        allocator.free(self.path);
        if (self.host) |v| allocator.free(v);
        if (self.origin) |v| allocator.free(v);
        if (self.ws_key) |v| allocator.free(v);
        if (self.ws_version) |v| allocator.free(v);
    }
};

// ============================================================================
// Connections: a reader and a writer thread each
// ============================================================================

/// An in-process CDP client's end of its connection (`Server.openLocal`):
/// used by one thread. `send` posts a message as a connection's reader posts
/// one; `receive` takes what the server sent, in order, from the outbound a
/// writer thread would drain.
pub const LocalLink = struct {
    connection: *Connection,
    allocator: Allocator,
    /// Taken from the outbound and not yet returned by `receive`.
    pending: std.ArrayList(outbound.Item) = .empty,
    closed: bool = false,

    /// Post `text` (copied) to the devtools thread. error.Closed once the
    /// connection has ended.
    pub fn send(self: *LocalLink, text: []const u8) !void {
        if (self.closed or self.connection.outbound.isClosed()) return error.Closed;
        const copy = try self.allocator.dupe(u8, text);
        if (!self.connection.server.postTask(MessageTask, .{ .connection = self.connection.retain(), .text = copy })) return error.Closed;
    }

    /// The next message the server sent, OWNED (`allocator`); waits up to
    /// `timeout_ns` (null: until one comes). Null on timeout or when the
    /// connection has ended with nothing left.
    pub fn receive(self: *LocalLink, timeout_ns: ?u64) ?[]u8 {
        var waited = false;
        while (true) {
            while (self.pending.items.len > 0) {
                const item = self.pending.orderedRemove(0);
                if (item.kind == .message) return item.bytes;
                self.allocator.free(item.bytes);
            }
            if (self.closed) return null;
            const state = self.connection.outbound.takeAll(&self.pending) catch return null;
            if (self.pending.items.len > 0) continue;
            if (state.closed) {
                self.closed = true;
                return null;
            }
            // A timed wait that returned with nothing: the time is up (a
            // spurious return only shortens it; callers keep a deadline).
            if (timeout_ns) |ns| if (waited or ns == 0) return null;
            self.connection.outbound.wait(timeout_ns);
            waited = true;
        }
    }

    /// End the connection (its sessions detach, as a closed socket's) and
    /// free the link.
    pub fn close(self: *LocalLink) void {
        const server = self.connection.server;
        const id = self.connection.id;
        _ = server.postTask(ClosedTask, .{ .connection = self.connection.retain() });
        for (self.pending.items) |item| self.allocator.free(item.bytes);
        self.pending.deinit(self.allocator);
        // A last release frees the connection through the server, which the
        // open link keeps from stopping until the next line.
        self.connection.release();
        // No longer open: the server may stop from here on, and nothing
        // below reads it (`allocator` is the embedder's, copied).
        server.forgetLocalLink(id);
        self.allocator.destroy(self);
    }
};

pub const Connection = struct {
    server: *Server,
    /// Set by the devtools thread when it lists the connection.
    id: u32,
    transport: Transport,
    outbound: *outbound.Outbound,
    /// How the writer frames a message: set by the devtools thread when a
    /// WebSocket upgrade is accepted, or at once for the pipe.
    mode: std.atomic.Value(Mode) = .init(.http),
    refs: std.atomic.Value(u32) = .init(1),
    /// `shutdown` ran: the connection has ended. The pipe's reader ends when
    /// it sees this - shutdown(2) does nothing to a pipe, so a client that
    /// keeps its end open would otherwise hold the reader, and Server.stop
    /// with it, for ever; `read_wake` ends its wait.
    shut: std.atomic.Value(bool) = .init(false),
    /// A pipe's: what `shutdown` wakes the reader's wait with (it has no
    /// timeout). Null for a socket, whose shutdown ends a blocked read.
    read_wake: ?platform.DevtoolsWake = null,
    /// The devtools thread's: the connection's own session (no sessionId).
    implicit_session: ?*targets.Session = null,

    pub const Transport = union(enum) {
        socket: platform.DevtoolsStream,
        pipe: platform.DevtoolsPipe,
        /// An in-process client (`LocalLink`: Crane's MCP server, lane
        /// mcp1): no descriptor, no reader or writer thread - the client
        /// posts its messages and takes its answers from the outbound itself.
        local,
    };

    pub const Mode = enum(u8) { http, websocket, pipe };

    fn create(server: *Server, transport: Transport) !*Connection {
        const self = try server.allocator.create(Connection);
        errdefer server.allocator.destroy(self);
        const read_wake: ?platform.DevtoolsWake = switch (transport) {
            .socket, .local => null,
            .pipe => try platform.devtoolsWakeNew(),
        };
        errdefer if (read_wake) |w| platform.devtoolsWakeClose(w);
        self.* = .{
            .server = server,
            .id = @atomicRmw(u32, &server.next_connection_id, .Add, 1, .monotonic),
            .transport = transport,
            .outbound = try outbound.Outbound.create(server.allocator),
            .read_wake = read_wake,
        };
        return self;
    }

    fn retain(self: *Connection) *Connection {
        _ = self.refs.fetchAdd(1, .monotonic);
        return self;
    }

    fn release(self: *Connection) void {
        if (self.refs.fetchSub(1, .acq_rel) != 1) return;
        switch (self.transport) {
            .socket => |s| platform.devtoolsClose(s),
            .pipe => |p| {
                platform.devtoolsClose(p.read);
                platform.devtoolsClose(p.write);
            },
            .local => {},
        }
        if (self.read_wake) |w| platform.devtoolsWakeClose(w);
        self.outbound.release();
        self.server.allocator.destroy(self);
    }

    /// End both directions: a socket's reader's read returns 0; a pipe's
    /// reader's wait is woken and it sees `shut`.
    fn shutdown(self: *Connection) void {
        self.shut.store(true, .release);
        if (self.read_wake) |w| platform.devtoolsWake(w);
        switch (self.transport) {
            .socket => |s| platform.devtoolsShutdown(s),
            .pipe => |p| {
                platform.devtoolsShutdown(p.read);
                platform.devtoolsShutdown(p.write);
            },
            // The client sees the outbound closed (`LocalLink.receive`).
            .local => {},
        }
    }

    fn startThreads(self: *Connection) !void {
        _ = self.server.live_threads.fetchAdd(2, .acq_rel);
        const reader = platform.spawnThread(.{ .name = .from("devtools-read") }, readerMain, self.retain()) catch |err| {
            self.release();
            self.threadEnded();
            self.threadEnded();
            return err;
        };
        platform.detachThread(reader);
        const writer = platform.spawnThread(.{ .name = .from("devtools-write") }, writerMain, self.retain()) catch |err| {
            self.release();
            self.threadEnded();
            // The reader runs on; shutting down ends it.
            self.shutdown();
            return err;
        };
        platform.detachThread(writer);
    }

    fn threadEnded(self: *Connection) void {
        threadEndedOn(self.server);
    }

    /// A reader or writer of `server` is done with every connection it held
    /// (its last touch of either): Server.stop may go on.
    fn threadEndedOn(server: *Server) void {
        _ = server.live_threads.fetchSub(1, .acq_rel);
        futexIo().futexWake(u32, &server.live_threads.raw, 1);
    }

    fn readStream(self: *Connection) platform.DevtoolsStream {
        return switch (self.transport) {
            .socket => |s| s,
            .pipe => |p| p.read,
            .local => unreachable, // no reader thread
        };
    }

    fn writeStream(self: *Connection) platform.DevtoolsStream {
        return switch (self.transport) {
            .socket => |s| s,
            .pipe => |p| p.write,
            .local => unreachable, // no writer thread
        };
    }

    fn readerMain(context: ?*anyopaque) callconv(.c) void {
        const self: *Connection = @ptrCast(@alignCast(context.?));
        const server = self.server;
        defer {
            _ = server.postTask(ClosedTask, .{ .connection = self.retain() });
            // The thread's reference goes BEFORE the thread says it ended:
            // Server.stop returns - and frees the server, whose allocator
            // frees a connection - once no reader or writer is live, so a
            // release after that could be the last one, made on a freed
            // server or after the embedder's allocator checked for leaks
            // (lane tpf: the replay tests' DebugAllocator reported the
            // Connection, its Outbound and its queue leaked).
            self.release();
            threadEndedOn(server);
        }
        switch (self.transport) {
            .socket => self.readSocket(),
            .pipe => self.readPipe(),
            .local => unreachable, // no reader thread
        }
    }

    /// The HTTP request head; then WebSocket frames if it was an upgrade.
    fn readSocket(self: *Connection) void {
        const allocator = self.server.allocator;
        var head: std.ArrayList(u8) = .empty;
        defer head.deinit(allocator);
        var chunk: [16 * 1024]u8 = undefined;
        var arena_state = std.heap.ArenaAllocator.init(allocator);
        defer arena_state.deinit();
        const request: http.Request = while (true) {
            const n = platform.devtoolsRead(self.readStream(), &chunk) catch return;
            if (n == 0) return;
            head.appendSlice(allocator, chunk[0..n]) catch return;
            switch (http.parseRequest(arena_state.allocator(), head.items) catch return) {
                .incomplete => continue,
                .bad => {
                    const bytes = http.response(allocator, 400, http.text_type, "") catch return;
                    self.outbound.pushRaw(bytes);
                    self.outbound.finish();
                    return self.drain();
                },
                .request => |r| break r,
            }
        };
        const owned = OwnedRequest.from(allocator, &request) catch return;
        const upgrade = owned.upgrade;
        if (!self.server.postTask(HttpTask, .{ .connection = self.retain(), .request = owned })) return;
        if (!upgrade) return self.drain();

        // WebSocket frames, from the bytes after the head on.
        var decoder = ws.Decoder.init(allocator);
        defer decoder.deinit();
        decoder.feed(head.items[request.head_len..]) catch return;
        while (true) {
            while (decoder.next() catch return) |event| {
                switch (event) {
                    .text => |text| {
                        const owned_text = allocator.dupe(u8, text) catch return;
                        if (!self.server.postTask(MessageTask, .{ .connection = self.retain(), .text = owned_text })) return;
                    },
                    // A CDP message is text; Chrome's server takes nothing
                    // else (RFC 6455 7.4.1: 1003 for data it cannot accept).
                    .binary => return self.closeWith(.unsupported_data),
                    .ping => |payload| {
                        const pong = ws.encodeFrame(allocator, .pong, payload) catch return;
                        self.outbound.pushRaw(pong);
                    },
                    .pong => {},
                    // 5.5.1: answer a close with a close, then end.
                    .close => return self.closeWith(.normal),
                    .fail => |code| return self.closeWith(code),
                }
            }
            const n = platform.devtoolsRead(self.readStream(), &chunk) catch return;
            if (n == 0) return;
            decoder.feed(chunk[0..n]) catch return;
        }
    }

    fn closeWith(self: *Connection, code: ws.CloseCode) void {
        const frame = ws.encodeClose(self.server.allocator, code) catch return;
        self.outbound.pushRaw(frame);
        self.outbound.finish();
        self.drain();
    }

    /// Read until the peer or the writer ends the connection.
    fn drain(self: *Connection) void {
        var chunk: [4096]u8 = undefined;
        while (true) {
            const n = platform.devtoolsRead(self.readStream(), &chunk) catch return;
            if (n == 0) return;
        }
    }

    /// --remote-debugging-pipe: messages separated by NUL
    /// (devtools_pipe_handler.cc PipeReader::ReadLoop, kNullCharacter).
    ///
    /// The reader ends at the client's EOF, or once its connection is shut,
    /// without the client's EOF. Chrome's PipeIOBase::Shutdown
    /// (devtools_pipe_handler.cc, BSD-3; reproduced, not copied) sets
    /// shutting_down_, "discards" the read end (shutdown(2) on POSIX, which
    /// ends a read of the socketpairs libuv gives a child's stdio, but not of
    /// a real pipe; CancelIoEx on Windows) and never waits for the reader:
    /// its join is a CONTINUE_ON_SHUTDOWN pool task. Crane's reader points
    /// at its server, which Server.stop frees once its readers end, so it
    /// may not be left behind: its wait (no timeout) is woken by `shutdown`
    /// (`read_wake`) and it checks `shut` - the reader ends at the
    /// connection's end, whatever the client does with its descriptors.
    fn readPipe(self: *Connection) void {
        const allocator = self.server.allocator;
        var pending: std.ArrayList(u8) = .empty;
        defer pending.deinit(allocator);
        var chunk: [64 * 1024]u8 = undefined;
        while (true) {
            if (self.shut.load(.acquire)) return;
            // Null: `shutdown` woke the wait.
            const n = (platform.devtoolsReadOrWake(self.readStream(), &chunk, self.read_wake.?) catch return) orelse return;
            if (n == 0) return;
            var rest = chunk[0..n];
            while (std.mem.indexOfScalar(u8, rest, 0)) |end| {
                pending.appendSlice(allocator, rest[0..end]) catch return;
                const message = pending.toOwnedSlice(allocator) catch return;
                if (!self.server.postTask(MessageTask, .{ .connection = self.retain(), .text = message })) return;
                rest = rest[end + 1 ..];
            }
            pending.appendSlice(allocator, rest) catch return;
            // Chrome's pipe reader caps a message at 256 MiB.
            if (pending.items.len > ws.max_message_bytes) return;
        }
    }

    fn writerMain(context: ?*anyopaque) callconv(.c) void {
        const self: *Connection = @ptrCast(@alignCast(context.?));
        const server = self.server;
        defer {
            // As the reader's: release, then say the thread ended.
            self.release();
            threadEndedOn(server);
        }
        const allocator = self.server.allocator;
        var items: std.ArrayList(outbound.Item) = .empty;
        defer items.deinit(allocator);
        while (true) {
            self.outbound.wait(null);
            items.clearRetainingCapacity();
            const state = self.outbound.takeAll(&items) catch continue;
            var failed = false;
            for (items.items) |item| {
                defer allocator.free(item.bytes);
                if (failed or state.closed) continue;
                self.write(item) catch {
                    failed = true;
                };
            }
            if (failed or state.closed or (state.finishing and items.items.len == 0)) break;
            if (state.finishing) continue;
        }
        // The writer is done: so is the connection.
        self.outbound.close();
        self.shutdown();
    }

    fn write(self: *Connection, item: outbound.Item) !void {
        const stream = self.writeStream();
        switch (item.kind) {
            .raw => try platform.devtoolsWrite(stream, .from(item.bytes)),
            .message => switch (self.mode.load(.acquire)) {
                .websocket => {
                    const frame = try ws.encodeFrame(self.server.allocator, .text, item.bytes);
                    defer self.server.allocator.free(frame);
                    try platform.devtoolsWrite(stream, .from(frame));
                },
                .pipe => {
                    try platform.devtoolsWrite(stream, .from(item.bytes));
                    try platform.devtoolsWrite(stream, .from("\x00"));
                },
                // A message before an upgrade completed: nothing to send it on.
                .http => {},
            },
        }
    }
};

/// A tab reserved for Target.createTarget whose target was closed before the
/// tab was made (Server.cancelled_tabs).
const CancelledTab = struct {
    context: *targets.Context,
    tab: host_bridge.TabId,
};

/// A Page.navigate's wait on its tab's running script (Server.watchNavigate).
/// An abort asked for `tab`, renewed every `Server.abort_renew_ms` from
/// `next_ms` while undecided, until `end_ms`.
const AbortWatch = struct {
    context: *targets.Context,
    tab: host_bridge.TabId,
    next_ms: i64,
    end_ms: i64,
};

const NavigateWatch = struct {
    context: *targets.Context,
    tab: host_bridge.TabId,
    deadline_ms: i64,
    /// A reference.
    marker: *NavigateMarker,
};

/// What goes ahead of a Page.navigate to the Browser's thread: run there,
/// the navigation is not held behind a script. Two references - the
/// watch's and the posted marker's - the last release frees it, on either
/// thread.
const NavigateMarker = struct {
    allocator: Allocator,
    refs: std.atomic.Value(u32) = .init(2),
    started: std.atomic.Value(bool) = .init(false),

    fn release(self: *NavigateMarker) void {
        if (self.refs.fetchSub(1, .acq_rel) == 1) self.allocator.destroy(self);
    }

    fn run(context: ?*anyopaque, _: *host_bridge.Browser) void {
        const self: *NavigateMarker = @ptrCast(@alignCast(context.?));
        self.started.store(true, .release);
        self.release();
    }

    fn drop(context: ?*anyopaque) void {
        const self: *NavigateMarker = @ptrCast(@alignCast(context.?));
        self.release();
    }
};

test "Browser.getVersion's product is Crane/<build.zig.zon's version>, whole, as Chrome's names its full version" {
    const defaults: Options = .{ .default_host = undefined };
    try std.testing.expectEqualStrings("Crane/" ++ build_options.crane_version, defaults.product);
}

test "Browser.getVersion's revision is @<commit> for a hex commit, empty when the build names none" {
    try std.testing.expectEqualStrings("@0123456789abcdef0123456789abcdef01234567", comptime revisionOf("0123456789abcdef0123456789abcdef01234567"));
    try std.testing.expectEqualStrings("", comptime revisionOf("unknown"));
    try std.testing.expectEqualStrings("", comptime revisionOf(""));
    const defaults: Options = .{ .default_host = undefined };
    try std.testing.expectEqualStrings(comptime revisionOf(build_options.crane_git_sha), defaults.revision);
}
