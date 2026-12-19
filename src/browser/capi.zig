//! The host API's C ABI (include/crane.h; the instances design, 5.2; lane
//! cdph): Browsers on threads of their own (BrowserHost) and their tabs,
//! for an embedder that is not Zig. Every call is thread-safe and blocks its
//! caller until the Browser's thread has answered; called from the Browser's
//! own thread - an event callback - a tab call returns
//! CRANE_ERR_WRONG_THREAD (no re-entrant commands). Strings out are UTF-8,
//! owned by the result, freed by its `_free`. Every options struct starts
//! with `struct_size`, so the ABI can grow.
//!
//! The library root (src/lib_exports.zig) references this file, which emits
//! the `crane_*` symbols; no other artifact does.

const std = @import("std");
const engine = @import("engine");
const browser_mod = @import("Browser.zig");
const Browser = browser_mod.Browser;
const BrowserConfig = browser_mod.BrowserConfig;
const BrowserHost = @import("BrowserHost.zig").BrowserHost;
const host_events = @import("host_events.zig");
const Process = @import("process.zig").Process;

/// Every allocation the ABI hands out or keeps: malloc's, thread-safe.
// direct-allocator: C ABI host allocator for external embedder handles and strings returned across include/crane.h
const allocator = std.heap.c_allocator;

// The ABI's declarations - every status, enum, constant and struct
// include/crane.h names - live in capi_types.zig, which imports nothing, so
// tools/c_abi_view.zig's test checks them against the C compiler's view of
// the header without compiling Crane (GitHub #521). Re-exported here under
// the same names; the test at the end of this file fails on an extern type
// or ABI enum declared here instead.
const types = @import("capi_types.zig");
pub const TabId = types.TabId;
pub const Status = types.Status;
pub const Readiness = types.Readiness;
pub const ProcessOptions = types.ProcessOptions;
pub const ProxyKind = types.ProxyKind;
pub const Proxy = types.Proxy;
pub const EventKind = types.EventKind;
pub const CrashReason = types.CrashReason;
pub const NavigationInitiator = types.NavigationInitiator;
pub const ReadyOutcome = types.ReadyOutcome;
pub const SameDocumentKind = types.SameDocumentKind;
pub const AbortReason = types.AbortReason;
pub const DialogKind = types.DialogKind;
pub const committed_error_page = types.committed_error_page;
pub const committed_restored = types.committed_restored;
pub const Event = types.Event;
pub const EventFn = types.EventFn;
pub const BrowserOptions = types.BrowserOptions;
pub const FocusMode = types.FocusMode;
pub const ColorScheme = types.ColorScheme;
pub const TabInfo = types.TabInfo;
pub const NavigateResult = types.NavigateResult;
pub const EvaluateResult = types.EvaluateResult;
pub const eval_await_promise = types.eval_await_promise;
pub const eval_user_activation = types.eval_user_activation;
pub const eval_timeout_none = types.eval_timeout_none;
pub const EvaluateOptions = types.EvaluateOptions;
pub const McpOptions = types.McpOptions;
pub const McpInfo = types.McpInfo;

/// The ABI's `crane_browser_t`.
pub const Handle = CBrowser;

/// What the ABI's browser handle is: a BrowserHost and the embedder's event
/// callback, which a listener on the Browser's thread calls.
const CBrowser = struct {
    host: *BrowserHost,
    on_event: ?EventFn,
    event_context: ?*anyopaque,
    answers_dialogs: bool = false,
    /// Optional active Streamable HTTP MCP server owned by this Browser
    /// (stopped by crane_browser_stop_mcp or crane_browser_destroy).
    mcp_handle: ?*anyopaque = null,
    mcp_stop: ?*const fn (*anyopaque) void = null,
    /// Copies of what the options borrowed, kept for the Browser's life.
    strings: std.ArrayListUnmanaged([]u8) = .empty,

    pub fn browserHost(self: *CBrowser) *BrowserHost {
        return self.host;
    }

    pub fn hasMcp(self: *const CBrowser) bool {
        return self.mcp_handle != null;
    }

    pub fn attachMcp(self: *CBrowser, handle: *anyopaque, stop_fn: *const fn (*anyopaque) void) void {
        self.mcp_handle = handle;
        self.mcp_stop = stop_fn;
    }

    pub fn detachMcp(self: *CBrowser) void {
        const handle = self.mcp_handle orelse return;
        const stop_fn = self.mcp_stop;
        self.mcp_handle = null;
        self.mcp_stop = null;
        if (stop_fn) |f| f(handle);
    }

    fn listener(self: *CBrowser) host_events.Listener {
        return .{ .context = self, .on_event = deliver };
    }

    /// On the Browser's thread: the embedder's callback, given the event.
    fn deliver(context: *anyopaque, event: *const host_events.Event) void {
        const self: *CBrowser = @ptrCast(@alignCast(context));
        // A dialog is claimed whether or not anyone listens: the embedder
        // said it answers them.
        if (event.* == .dialog_opening and self.answers_dialogs) event.dialog_opening.claim.* = true;
        const callback = self.on_event orelse return;
        var strings: CallStrings = .{};
        defer strings.deinit();
        var out: Event = .{ .struct_size = @sizeOf(Event), .kind = 0, .tab = 0, .related = 0, .created_by_web_content = false, .url = null };
        switch (event.*) {
            .tab_created => |created| {
                out.kind = @backingInt(EventKind.tab_created);
                out.tab = created.tab;
                out.related = created.opener orelse 0;
                out.created_by_web_content = created.made_by == .page;
                out.url = strings.z(created.url);
            },
            .tab_destroyed => |destroyed| {
                out.kind = @backingInt(EventKind.tab_destroyed);
                out.tab = destroyed.tab;
            },
            .frame_created => |frame| {
                out.kind = @backingInt(EventKind.frame_created);
                out.tab = frame.navigable;
                out.related = frame.parent;
            },
            .frame_destroyed => |frame| {
                out.kind = @backingInt(EventKind.frame_destroyed);
                out.tab = frame.navigable;
            },
            .navigation => |milestone| if (!navigationEvent(&out, &strings, milestone)) return,
            .document_start => |start| {
                out.kind = @backingInt(EventKind.document_start);
                out.tab = start.navigable_id;
                out.navigation_id = start.navigation_id;
            },
            .dialog_opening => |opening| {
                out.kind = @backingInt(EventKind.dialog_opening);
                out.tab = opening.tab;
                out.related = opening.navigable;
                out.detail = dialogKind(opening.kind);
                out.url = strings.z(opening.url);
                out.message = strings.z(opening.message);
                out.extra = strings.z(opening.default_prompt);
            },
            .dialog_closed => |closed| {
                out.kind = @backingInt(EventKind.dialog_closed);
                out.tab = closed.tab;
                out.related = closed.navigable;
                out.detail = dialogKind(closed.kind);
                out.flag = closed.accepted;
                out.message = strings.z(closed.user_input);
            },
            // A host's own bookkeeping (CDP's lazy contexts and file chooser
            // interception): not C events.
            .frame_touched, .file_chooser_opening, .ended_by_host => return,
            // The Browser crashed (GH #418, [ruling oom418-5]): an embedder's
            // pages are gone, and it hears so before their tab_destroyed.
            .crashed => |crash| {
                out.kind = @backingInt(EventKind.crashed);
                out.detail = switch (crash.reason) {
                    .out_of_memory => @backingInt(CrashReason.out_of_memory),
                };
            },
            .window_open => |opened| {
                out.kind = @backingInt(EventKind.window_open);
                out.tab = opened.tab;
                out.related = opened.navigable;
                out.url = strings.z(opened.url);
                out.message = strings.z(opened.name);
                out.extra = strings.joined(opened.features, ',');
                out.flag = opened.user_gesture;
            },
        }
        callback(self.event_context, &out);
    }

    fn addListener(ctx: ?*anyopaque, b: *Browser) void {
        const self: *CBrowser = @ptrCast(@alignCast(ctx.?));
        b.addListener(self.listener()) catch {};
    }

    fn removeListener(ctx: ?*anyopaque, b: *Browser) void {
        const self: *CBrowser = @ptrCast(@alignCast(ctx.?));
        b.removeListener(self.listener());
    }

    fn keep(self: *CBrowser, text: ?[*:0]const u8) !?[]const u8 {
        const t = text orelse return null;
        const copy = try allocator.dupe(u8, std.mem.span(t));
        errdefer allocator.free(copy);
        try self.strings.append(allocator, copy);
        return copy;
    }
};

/// A navigation milestone as a C event; false for the ones the tab and
/// frame events already are (a navigable made or destroyed).
fn navigationEvent(out: *Event, strings: *CallStrings, milestone: *const host_events.Milestone) bool {
    out.tab = milestone.navigable_id;
    out.navigation_id = milestone.navigation_id;
    switch (milestone.event) {
        .started => |started| {
            out.kind = @backingInt(EventKind.navigation_started);
            out.url = strings.z(started.url);
            out.detail = switch (started.initiator) {
                inline else => |tag| @backingInt(@field(NavigationInitiator, @tagName(tag))),
            };
        },
        .ready_to_commit => |ready| {
            out.kind = @backingInt(EventKind.navigation_ready);
            out.url = strings.z(ready.url);
            out.detail = switch (ready.outcome) {
                inline else => |tag| @backingInt(@field(ReadyOutcome, @tagName(tag))),
            };
            out.http_status = ready.status;
            out.extra = strings.z(ready.mime_type);
            out.message = strings.z(ready.error_text);
        },
        .committed => |committed| {
            out.kind = @backingInt(EventKind.navigation_committed);
            out.url = strings.z(committed.url);
            out.extra = strings.z(committed.mime_type);
            if (committed.error_page) out.detail |= committed_error_page;
            if (committed.restored) out.detail |= committed_restored;
        },
        .same_document => |same| {
            out.kind = @backingInt(EventKind.navigation_same_document);
            out.url = strings.z(same.url);
            out.detail = switch (same.kind) {
                inline else => |tag| @backingInt(@field(SameDocumentKind, @tagName(tag))),
            };
        },
        .aborted => |aborted| {
            out.kind = @backingInt(EventKind.navigation_aborted);
            out.detail = switch (aborted.reason) {
                inline else => |tag| @backingInt(@field(AbortReason, @tagName(tag))),
            };
        },
        .document_opened => |opened| {
            out.kind = @backingInt(EventKind.document_opened);
            out.url = strings.z(opened.url);
        },
        .dom_content_loaded => out.kind = @backingInt(EventKind.dom_content_loaded),
        .load => out.kind = @backingInt(EventKind.load),
        .stopped_loading => out.kind = @backingInt(EventKind.stopped_loading),
        .network_almost_idle => out.kind = @backingInt(EventKind.network_almost_idle),
        .network_idle => out.kind = @backingInt(EventKind.network_idle),
        // The request's start is DevTools' (its command hold), no C event.
        .navigable_created, .navigable_destroyed, .request_started => return false,
    }
    return true;
}

fn dialogKind(kind: host_events.DialogKind) u32 {
    return switch (kind) {
        inline else => |tag| @backingInt(@field(DialogKind, @tagName(tag))),
    };
}

/// The NUL-terminated copies one event's callback borrows, freed after it.
/// A copy that cannot be made is null.
const CallStrings = struct {
    made: [8][:0]u8 = undefined,
    len: usize = 0,

    fn z(self: *CallStrings, text: []const u8) ?[*:0]const u8 {
        if (self.len == self.made.len) return null;
        const copy = allocator.dupeSentinel(u8, text, 0) catch return null;
        self.made[self.len] = copy;
        self.len += 1;
        return copy.ptr;
    }

    /// `items` joined by `separator`.
    fn joined(self: *CallStrings, items: []const []const u8, separator: u8) ?[*:0]const u8 {
        var total: usize = 0;
        for (items) |item| total += item.len + 1;
        var buffer = std.ArrayListUnmanaged(u8).initCapacity(allocator, total) catch return null;
        defer buffer.deinit(allocator);
        for (items, 0..) |item, i| {
            if (i > 0) buffer.appendAssumeCapacity(separator);
            buffer.appendSliceAssumeCapacity(item);
        }
        return self.z(buffer.items);
    }

    fn deinit(self: *CallStrings) void {
        for (self.made[0..self.len]) |copy| allocator.free(copy);
        self.len = 0;
    }
};

fn statusOf(err: anyerror) Status {
    return switch (err) {
        error.OutOfMemory => .out_of_memory,
        error.NoSuchTab, error.NoSuchTraversable => .no_such_tab,
        error.InvalidUrl => .invalid_argument,
        error.WrongThread => .wrong_thread,
        error.NotSupported => .unsupported,
        error.Timeout => .timeout,
        error.NetworkError, error.NavigationAborted, error.NavigationTimedOut => .navigation_failed,
        error.ProcessNotStarted => .process_not_started,
        error.UserPromptOpen => .user_prompt_open,
        // A second live Browser on a profile directory (Browser.init's
        // profile lock).
        error.ProfileInUse => .profile_in_use,
        // crane_tab_close: the page's beforeunload prompt was answered
        // "stay" (Browser.closeTab). Until GitHub #538 it fell to internal.
        error.CloseCanceled => .close_canceled,
        else => .internal,
    };
}

/// The fields of `given` its struct_size covers, the rest at their defaults
/// (crane.h: every options struct starts with struct_size, so the ABI can
/// grow, and an older embedder's struct is shorter); null for a struct_size
/// too small to hold struct_size itself.
fn covered(comptime T: type, given: *const T) ?T {
    if (given.struct_size < @sizeOf(u32)) return null;
    var o: T = .{ .struct_size = @sizeOf(T) };
    const n = @min(given.struct_size, @sizeOf(T));
    const from: [*]const u8 = @ptrCast(given);
    @memcpy(std.mem.asBytes(&o)[0..n], from[0..n]);
    return o;
}

fn dupeZ(text: []const u8) ![*:0]u8 {
    return (try allocator.dupeSentinel(u8, text, 0)).ptr;
}

// ============================================================================
// The process
// ============================================================================

/// Start the process - the engine, every hook - once, before any Browser.
/// Call it first in `main`, before the embedder makes a thread that will
/// run Crane (engine.initializeBeforeThreadCreation: V8's thread isolation
/// key on x86-64 Linux, which only threads made after it can read).
pub export fn crane_process_init(options: ?*const ProcessOptions) callconv(.c) Status {
    // Only the fields the caller's struct_size covers, as every options
    // struct of crane.h is read (crane_browser_create's): a struct too
    // small to hold struct_size is refused, and what a shorter one lacks
    // keeps its default. Until GitHub #537 its fields were read whatever
    // struct_size said.
    var o: ProcessOptions = .{ .struct_size = @sizeOf(ProcessOptions) };
    if (options) |given| o = covered(ProcessOptions, given) orelse return .invalid_argument;
    // The platform's part of the process start before any thread (glibc's
    // one shared malloc arena; docs/platform-protocol.md 6.1), then the
    // engine's, whose platform starts the engine's workers.
    @import("platform").initializeBeforeThreadCreation();
    engine.initializeBeforeThreadCreation();
    const snapshot: ?[]const u8 = if (o.snapshot_path) |p| std.mem.span(p) else null;
    Process.ensureStarted(.{ .snapshot_path = snapshot }) catch return .internal;
    return .ok;
}

/// End the process, after its last Browser. The engine keeps its platform
/// until the process exits (V8 cannot start twice), so this only says the
/// embedder is done: nothing may be made after it.
pub export fn crane_process_shutdown() callconv(.c) void {}

// ============================================================================
// Browsers
// ============================================================================

/// A Browser on a thread of its own (BiDi browser.createUserContext; CDP
/// Target.createBrowserContext), in memory or on a profile directory
/// (`profile_dir`, as the Zig host's BrowserConfig.profile_dir;
/// docs/instances.md: one live Browser per directory -
/// CRANE_ERR_PROFILE_IN_USE for a second).
pub export fn crane_browser_create(options: ?*const BrowserOptions, out: ?*?*CBrowser) callconv(.c) Status {
    const result = out orelse return .invalid_argument;
    result.* = null;
    // crane_process_init comes first (crane.h): the C API never starts the
    // process itself, as Browser.init does for a Zig host - that start would
    // skip what crane_process_init does before the embedder's first thread
    // (engine.initializeBeforeThreadCreation). Until GitHub #539 it did, and
    // CRANE_ERR_PROCESS_NOT_STARTED was never returned.
    if (@import("dom").process_start.get().phase != .running) return .process_not_started;
    // Only the fields the caller's struct_size covers: an older embedder's
    // struct is shorter, and what it lacks keeps its default.
    var o: BrowserOptions = .{ .struct_size = @sizeOf(BrowserOptions) };
    if (options) |given| o = covered(BrowserOptions, given) orelse return .invalid_argument;
    const self = allocator.create(CBrowser) catch return .out_of_memory;
    self.* = .{ .host = undefined, .on_event = o.on_event, .event_context = o.event_context, .answers_dialogs = o.answers_dialogs };
    var config: BrowserConfig = .{ .accept_insecure_certs = o.accept_insecure_certs };
    const failed: ?Status = blk: {
        config.focus = switch (std.enums.fromInt(FocusMode, o.focus_mode) orelse break :blk .invalid_argument) {
            .every_tab => .every_tab,
            .active_tab => .active_tab,
        };
        config.preferences.color_scheme = switch (std.enums.fromInt(ColorScheme, o.color_scheme) orelse break :blk .invalid_argument) {
            .light => .light,
            .dark => .dark,
        };
        if (o.js_memory_limit != 0) config.js_memory_limit = std.math.cast(usize, o.js_memory_limit) orelse break :blk .invalid_argument;
        // The back/forward cache (GitHub #591): 0 keeps the defaults - 8
        // pages, 600 s - so a zeroed struct is Crane's; the switch turns it
        // off.
        if (o.back_forward_cache_size != 0) config.back_forward_cache_size = o.back_forward_cache_size;
        if (o.back_forward_cache_ttl_seconds != 0) config.back_forward_cache_ttl_seconds = o.back_forward_cache_ttl_seconds;
        if (o.disable_back_forward_cache) config.back_forward_cache_size = 0;
        // The testing APIs (GitHub #601): off unless the embedder asks.
        config.enable_test_utils = o.enable_test_utils;
        // Kept for the Browser's life, as every string the options borrow.
        config.profile_dir = self.keep(o.profile_dir) catch break :blk .out_of_memory;
        config.user_agent = self.keep(o.user_agent) catch break :blk .out_of_memory;
        if (o.proxy) |proxy| config.proxy = switch (std.enums.fromInt(ProxyKind, proxy.kind) orelse break :blk .invalid_argument) {
            .system => .system,
            .direct => .direct,
            .manual => .{ .manual = .{
                .http = self.keep(proxy.http) catch break :blk .out_of_memory,
                .https = self.keep(proxy.ssl) catch break :blk .out_of_memory,
                .no_proxy = self.keep(proxy.no_proxy) catch break :blk .out_of_memory,
            } },
            // A PAC file and auto-detection (WPAD) are 0.2's (the user's
            // ruling, 2026-11-23: "put in 0.2"; tmp/plans/queue-0.2.md):
            // explicit proxies only until then (docs/instances.md).
            .pac, .autodetect => break :blk .unsupported,
        };
        break :blk null;
    };
    if (failed) |status| {
        freeBrowser(self);
        return status;
    }
    self.host = BrowserHost.start(allocator, config) catch |err| {
        freeBrowser(self);
        return statusOf(err);
    };
    if (self.on_event != null or self.answers_dialogs) self.host.call(self, CBrowser.addListener) catch {};
    result.* = self;
    return .ok;
}

fn freeBrowser(self: *CBrowser) void {
    for (self.strings.items) |text| allocator.free(text);
    self.strings.deinit(allocator);
    allocator.destroy(self);
}

/// End a Browser: every tab closed without prompting, its thread joined.
/// Not from the Browser's own thread (an event callback).
pub export fn crane_browser_destroy(browser: ?*CBrowser) callconv(.c) void {
    const self = browser orelse return;
    if (self.host.isBrowserThread()) return;
    self.detachMcp();
    if (self.on_event != null or self.answers_dialogs) self.host.call(self, CBrowser.removeListener) catch {};
    self.host.stop();
    freeBrowser(self);
}

// ============================================================================
// Tabs
// ============================================================================

/// Open a tab (BiDi browsingContext.create; CDP Target.createTarget) at
/// `url` (NULL: about:blank).
pub export fn crane_tab_create(browser: ?*CBrowser, url: ?[*:0]const u8, background: bool, out: ?*u64) callconv(.c) Status {
    const self = browser orelse return .invalid_argument;
    const result = out orelse return .invalid_argument;
    const id = self.host.createTab(.{ .url = if (url) |u| std.mem.span(u) else null, .background = background }) catch |err| return statusOf(err);
    result.* = id;
    return .ok;
}

/// Every open tab, the first page's first. Free with crane_tab_info_free.
pub export fn crane_tab_list(browser: ?*CBrowser, out: ?*?[*]TabInfo, count: ?*usize) callconv(.c) Status {
    const self = browser orelse return .invalid_argument;
    const result = out orelse return .invalid_argument;
    const length = count orelse return .invalid_argument;
    result.* = null;
    length.* = 0;
    const tabs = self.host.listTabs(allocator) catch |err| return statusOf(err);
    defer Browser.freeTabs(allocator, tabs);
    const infos = allocator.alloc(TabInfo, tabs.len) catch return .out_of_memory;
    var made: usize = 0;
    for (tabs, 0..) |tab, i| {
        const url = dupeZ(tab.url) catch break;
        const title = dupeZ(tab.title) catch {
            allocator.free(std.mem.span(url));
            break;
        };
        infos[i] = .{ .id = tab.id, .opener = tab.opener orelse 0, .created_by_web_content = tab.made_by == .page, .url = url, .title = title };
        made += 1;
    }
    if (made != tabs.len) {
        crane_tab_info_free(infos.ptr, made);
        return .out_of_memory;
    }
    result.* = infos.ptr;
    length.* = tabs.len;
    return .ok;
}

pub export fn crane_tab_info_free(infos: ?[*]TabInfo, count: usize) callconv(.c) void {
    const list = infos orelse return;
    for (list[0..count]) |info| {
        allocator.free(std.mem.span(info.url));
        allocator.free(std.mem.span(info.title));
    }
    allocator.free(list[0..count]);
}

pub export fn crane_tab_activate(browser: ?*CBrowser, tab: u64) callconv(.c) Status {
    const self = browser orelse return .invalid_argument;
    self.host.activateTab(tab) catch |err| return statusOf(err);
    return .ok;
}

/// CRANE_READY_* as the host's readiness; an unknown value is "none".
fn navigateOptions(wait: c_int) BrowserHost.NavigateOptions {
    return .{ .wait = switch (wait) {
        @backingInt(Readiness.interactive) => .interactive,
        @backingInt(Readiness.complete) => .complete,
        else => .none,
    } };
}

/// HTML "navigate" a tab as the browser's UI does (BiDi
/// browsingContext.navigate), returning at `wait`. Free with
/// crane_navigate_result_free.
pub export fn crane_tab_navigate(browser: ?*CBrowser, tab: u64, url: ?[*:0]const u8, wait: c_int, out: ?*NavigateResult) callconv(.c) Status {
    const self = browser orelse return .invalid_argument;
    const target = url orelse return .invalid_argument;
    const landed = self.host.navigate(allocator, tab, std.mem.span(target), navigateOptions(wait)) catch |err| return statusOf(err);
    defer allocator.free(landed);
    if (out) |result| result.url = dupeZ(landed) catch return .out_of_memory;
    return .ok;
}

/// HTML "reload" a tab as the browser's reload button does.
pub export fn crane_tab_reload(browser: ?*CBrowser, tab: u64, wait: c_int, out: ?*NavigateResult) callconv(.c) Status {
    const self = browser orelse return .invalid_argument;
    const landed = self.host.reload(allocator, tab, navigateOptions(wait)) catch |err| return statusOf(err);
    defer allocator.free(landed);
    if (out) |result| result.url = dupeZ(landed) catch return .out_of_memory;
    return .ok;
}

pub export fn crane_navigate_result_free(result: ?*NavigateResult) callconv(.c) void {
    const r = result orelse return;
    if (r.url) |url| allocator.free(std.mem.span(url));
    r.url = null;
}

/// HTML "traverse the history by a delta" (BiDi traverseHistory): back -1,
/// forward +1. CRANE_ERR_INVALID_ARGUMENT when there is no entry there.
pub export fn crane_tab_traverse_history(browser: ?*CBrowser, tab: u64, delta: i32) callconv(.c) Status {
    const self = browser orelse return .invalid_argument;
    const queued = self.host.traverseHistory(tab, delta) catch |err| return statusOf(err);
    return if (queued) .ok else .invalid_argument;
}

/// Evaluate `source` (`len` bytes, UTF-8) in a tab (BiDi script.evaluate):
/// flags CRANE_EVAL_AWAIT_PROMISE, CRANE_EVAL_USER_ACTIVATION. An awaited
/// promise is waited for at most 30 s (CRANE_ERR_TIMEOUT). Free with
/// crane_evaluate_result_free.
pub export fn crane_tab_evaluate(browser: ?*CBrowser, tab: u64, source: ?[*]const u8, len: usize, flags: u32, out: ?*EvaluateResult) callconv(.c) Status {
    return evaluate(browser, tab, source, len, flags, default_evaluate_timeout_ms, out);
}

/// How long crane_tab_evaluate waits for an evaluation's answer, in ms:
/// WebDriver's default session script timeout (its timeouts configuration's
/// script item, initially 30,000).
const default_evaluate_timeout_ms: u64 = 30_000;

/// crane_tab_evaluate with options (GitHub #545): its flags and how long the
/// call waits - per call, as CDP's Runtime.evaluate takes `timeout` and
/// WebDriver's session script timeout changes between commands (Set
/// Timeouts). NULL options are crane_tab_evaluate's, with no flags;
/// timeout_ms 0 its 30 s, eval_timeout_none no limit (WebDriver's null).
pub export fn crane_tab_evaluate_with_options(browser: ?*CBrowser, tab: u64, source: ?[*]const u8, len: usize, options: ?*const EvaluateOptions, out: ?*EvaluateResult) callconv(.c) Status {
    if (browser == null or source == null or out == null) return .invalid_argument;
    var o: EvaluateOptions = .{ .struct_size = @sizeOf(EvaluateOptions) };
    if (options) |given| o = covered(EvaluateOptions, given) orelse return .invalid_argument;
    const timeout_ms: u64 = switch (o.timeout_ms) {
        0 => default_evaluate_timeout_ms,
        eval_timeout_none => std.math.maxInt(u64),
        else => |ms| ms,
    };
    return evaluate(browser, tab, source, len, o.flags, timeout_ms, out);
}

/// Evaluate `len` bytes of `source` in a tab, waiting `timeout_ms` for the
/// answer (BrowserHost.evaluate: error.Timeout after it; the script is not
/// stopped). The ABI's two evaluate calls.
fn evaluate(browser: ?*CBrowser, tab: u64, source: ?[*]const u8, len: usize, flags: u32, timeout_ms: u64, out: ?*EvaluateResult) Status {
    const self = browser orelse return .invalid_argument;
    const text = source orelse return .invalid_argument;
    const result = out orelse return .invalid_argument;
    result.* = .{};
    const answer = self.host.evaluate(allocator, tab, text[0..len], .{
        .await_promise = flags & eval_await_promise != 0,
        .user_activation = flags & eval_user_activation != 0,
    }, timeout_ms) catch |err| return statusOf(err);
    defer answer.deinit(allocator);
    result.exception = answer.kind == .exception;
    result.json = dupeZ(answer.json) catch return .out_of_memory;
    return .ok;
}

pub export fn crane_evaluate_result_free(result: ?*EvaluateResult) callconv(.c) void {
    const r = result orelse return;
    if (r.json) |json| allocator.free(std.mem.span(json));
    r.json = null;
}

/// HTML "close a top-level traversable" (BiDi browsingContext.close):
/// beforeunload only with `prompt_unload`; its prompt answered "stay" keeps
/// the tab open (CRANE_ERR_CLOSE_CANCELED).
pub export fn crane_tab_close(browser: ?*CBrowser, tab: u64, prompt_unload: bool) callconv(.c) Status {
    const self = browser orelse return .invalid_argument;
    self.host.closeTab(tab, .{ .prompt_unload = prompt_unload }) catch |err| return statusOf(err);
    return .ok;
}

/// Answer the simple dialog open in a tab (WebDriver's Accept Alert /
/// Dismiss Alert / Send Alert Text; CDP Page.handleJavaScriptDialog): from
/// any thread, the event callback included - the Browser's thread waits in
/// the dialog until it is answered. `text` (NULL: none) is what a prompt()
/// returns when accepted. CRANE_ERR_NO_SUCH_DIALOG when none is open.
pub export fn crane_tab_answer_dialog(browser: ?*CBrowser, tab: u64, accept: bool, text: ?[*:0]const u8) callconv(.c) Status {
    const self = browser orelse return .invalid_argument;
    const prompt_text: []const u8 = if (text) |t| std.mem.span(t) else "";
    return if (self.host.answerUserPrompt(tab, accept, prompt_text)) .ok else .no_such_dialog;
}

// ============================================================================
// Tests
// ============================================================================

// GitHub #521: crane.h's declarations are checked against capi_types.zig
// (tools/c_abi_view.zig's test), so an ABI type declared here instead would
// escape that check, and one capi_types.zig declares but this file does not
// re-export would be a name the exports cannot use.
test "the C ABI's extern types, enums and constants are capi_types.zig's, each re-exported here under its own name" {
    const here = @This();
    inline for (@typeInfo(here).@"struct".decl_names) |decl_name| {
        const value = @field(here, decl_name);
        if (@TypeOf(value) != type) continue;
        switch (@typeInfo(value)) {
            .@"struct" => |s| if (s.layout == .@"extern") {
                if (!@hasDecl(types, decl_name) or @field(types, decl_name) != value) {
                    std.debug.print("capi.zig declares the extern struct {s} itself: move it to capi_types.zig\n", .{decl_name});
                    return error.AbiTypeOutsideCapiTypes;
                }
            },
            .@"enum" => if (!@hasDecl(types, decl_name) or @field(types, decl_name) != value) {
                std.debug.print("capi.zig declares the enum {s} itself: move it to capi_types.zig\n", .{decl_name});
                return error.AbiTypeOutsideCapiTypes;
            },
            else => {},
        }
    }
    inline for (@typeInfo(types).@"struct".decl_names) |decl_name| {
        if (!@hasDecl(here, decl_name)) {
            std.debug.print("capi_types.zig declares {s}, which capi.zig does not re-export\n", .{decl_name});
            return error.AbiTypeNotReExported;
        }
        const theirs = @field(types, decl_name);
        const ours = @field(here, decl_name);
        if (@TypeOf(theirs) == type) {
            try std.testing.expect(@TypeOf(ours) == type and ours == theirs);
        } else {
            try std.testing.expectEqual(theirs, ours);
        }
    }
}
