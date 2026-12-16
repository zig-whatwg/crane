//! The Storage domain's cookie commands, on the devtools thread (GH #229):
//! Storage.getCookies, Storage.setCookies and Storage.clearCookies - what
//! Puppeteer's BrowserContext.cookies()/setCookie() and Playwright's
//! BrowserContext.cookies()/addCookies()/clearCookies() send on the browser
//! session, naming their context by browserContextId.
//!
//! Chrome's StorageHandler (content/browser/devtools/protocol/
//! storage_handler.cc, Chromium 157.0.8103.78; BSD-3, reproduced, not
//! copied): GetCookies, SetCookies and ClearCookies, each after
//! FindStoragePartition - a browserContextId only on the browser target
//! ("browserContextId is only allowed for Browser target"), the context it
//! names ("Failed to find browser context for id <id>": BrowserHandler::
//! FindBrowserContext) or, with none, the DEFAULT context, on a page's
//! session too - and the cookies through NetworkHandler's own steps
//! (src/devtools/cookies.zig). Chrome for Testing 157 answered so over raw
//! CDP (lane cookie1, tmp/probes/cookie1/result-probe1-chrome-1.txt, H1-H14),
//! and a tab target's session, which has no StorageHandler
//! (web_contents_devtools_agent_host.cc), answers "wasn't found".
//!
//! A context's jar is its Browser's (Browser.cookie_jar: its Profile's
//! where Browsers share one, lane conc1 B1b), reached by a task posted to
//! that Browser's thread, which answers - as browser_target.zig's
//! WindowTask - until a context's Profile is reached from here directly
//! (tmp/plans/conc1-design.md B6; [ruling cookie1-3]). A page session's
//! Storage commands come here too (server.zig), as Chrome answers them in
//! the browser process.

const std = @import("std");
const protocol = @import("../protocol/root.zig");
const dispatch = @import("../dispatch.zig");
const json_rpc = @import("../json_rpc.zig");
const targets = @import("../targets.zig");
const host_bridge = @import("../host_bridge.zig");
const browser_side = @import("../browser_side.zig");
const cookies = @import("../cookies.zig");
const cookiestore = @import("cookiestore");
const platform = @import("platform");
const Session = targets.Session;
const Server = @import("../server.zig").Server;

const get_cookies = "Storage.getCookies";
const set_cookies = "Storage.setCookies";
const clear_cookies = "Storage.clearCookies";

/// The commands' answers, as Reply types.
const GetCookies = struct {
    pub const method = get_cookies;
    pub const Result = struct { cookies: []const protocol.Network.Cookie };
};
const SetCookies = struct {
    pub const method = set_cookies;
    pub const Result = struct {};
};
const ClearCookies = struct {
    pub const method = clear_cookies;
    pub const Result = struct {};
};

/// Whether a page session's `method` is answered here rather than by its
/// page (server.zig routes it).
pub fn answeredOnDevtoolsThread(method: []const u8) bool {
    return std.mem.eql(u8, method, get_cookies) or std.mem.eql(u8, method, set_cookies) or std.mem.eql(u8, method, clear_cookies);
}

/// dispatch.zig's raw entry: the params are read here, for a cookie's
/// string enums are taken as Chrome takes them (cookies.Param).
pub fn dispatchRaw(session: *Session, method: []const u8, raw: []const u8) bool {
    if (!answeredOnDevtoolsThread(method)) return false;
    // Only the browser target's and a page's sessions have a StorageHandler.
    if (session.kind != .browser and session.kind != .page) return false;
    var arena_state = std.heap.ArenaAllocator.init(session.link.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const parsed = json_rpc.parse(arena, raw) catch {
        dispatch.sendError(session.link, null, @backingInt(json_rpc.Code.internal_error), "Out of memory", null);
        return true;
    };
    const command = switch (parsed) {
        .failure => |f| {
            dispatch.sendError(session.link, f.id, @backingInt(f.code), f.message, null);
            return true;
        },
        .command => |c| c,
    };
    answer(session, arena, &command) catch |err| {
        const message: []const u8 = if (err == error.OutOfMemory) "Out of memory" else @errorName(err);
        dispatch.sendError(session.link, command.id, @backingInt(json_rpc.Code.internal_error), message, null);
    };
    return true;
}

fn answer(session: *Session, arena: std.mem.Allocator, command: *const json_rpc.Command) !void {
    const link = session.link;
    const Op = enum { get, set, clear };
    const op: Op = if (std.mem.eql(u8, command.method, get_cookies)) .get else if (std.mem.eql(u8, command.method, set_cookies)) .set else .clear;
    // The params, as crdtp decodes them before the handler runs.
    const Params = struct { browserContextId: ?[]const u8 = null };
    const SetParams = struct { cookies: []const cookies.Param, browserContextId: ?[]const u8 = null };
    var context_id: ?[]const u8 = null;
    var cookies_json: ?[]u8 = null;
    switch (op) {
        .get, .clear => {
            const params = std.json.parseFromValueLeaky(Params, arena, command.params, .{ .ignore_unknown_fields = true }) catch |err| {
                return dispatch.sendError(link, command.id, @backingInt(json_rpc.Code.invalid_params), "Invalid parameters", @errorName(err));
            };
            context_id = params.browserContextId;
        },
        .set => {
            const params = std.json.parseFromValueLeaky(SetParams, arena, command.params, .{ .ignore_unknown_fields = true }) catch |err| {
                return dispatch.sendError(link, command.id, @backingInt(json_rpc.Code.invalid_params), "Invalid parameters", @errorName(err));
            };
            for (params.cookies) |param| if (!param.decoded()) {
                return dispatch.sendError(link, command.id, @backingInt(json_rpc.Code.invalid_params), "Invalid parameters", null);
            };
            context_id = params.browserContextId;
            // The cookies go to the Browser's thread as JSON: its task owns
            // them, this message's arena does not outlive the call.
            cookies_json = try std.json.Stringify.valueAlloc(arena, command.params.object.get("cookies").?, .{});
        },
    }
    // FindStoragePartition.
    if (context_id != null and session.kind != .browser) {
        return dispatch.sendError(link, command.id, @backingInt(json_rpc.Code.invalid_params), "browserContextId is only allowed for Browser target", null);
    }
    const server: *Server = @ptrCast(@alignCast(session.server));
    const context = server.findContext(context_id) orelse {
        if (context_id) |id| {
            const message = try std.fmt.allocPrint(arena, "Failed to find browser context for id {s}", .{id});
            return dispatch.sendError(link, command.id, @backingInt(json_rpc.Code.invalid_params), message, null);
        }
        return dispatch.sendError(link, command.id, @backingInt(json_rpc.Code.server_error), "Browser context management is not supported.", null);
    };
    // A context whose renderer ended with its last tab (GH #196): its
    // cookies are its Profile's jar, answered here on the devtools thread -
    // as Chrome answers all three from the browser context's storage
    // partition in the browser process, never through a renderer
    // (content/browser/devtools/protocol/storage_handler.cc, StorageHandler::
    // GetCookies, SetCookies, ClearCookies: FindStoragePartition, then
    // GetCookieManagerForBrowserProcess(); chromium 354778f756b8). The jar is
    // the one every Browser of the Profile shares across threads; a crashed
    // tab's cookie commands use it here too (network.answerWithJar). A live
    // renderer answers on its Browser's thread, below, as before.
    if (context.retired) if (context.profile) |profile| if (profile.scope.existing(cookiestore.CookieJar)) |jar| {
        // The cookies' JSON is this message's arena's, which outlives the call.
        CookieTask.answerWith(jar, switch (op) {
            .get => .{ .get = .{ .link = link.retain(), .id = command.id } },
            .set => .{ .set = .{ .reply = .{ .link = link.retain(), .id = command.id }, .cookies_json = cookies_json.? } },
            .clear => .{ .clear = .{ .link = link.retain(), .id = command.id } },
        }, session.link.allocator);
        return;
    };
    const side = context.side;
    const task = try side.allocator.create(CookieTask);
    errdefer side.allocator.destroy(task);
    const owned_json: ?[]u8 = if (cookies_json) |text| try side.allocator.dupe(u8, text) else null;
    errdefer if (owned_json) |text| side.allocator.free(text);
    task.* = .{
        .side = side.retain(),
        .op = switch (op) {
            .get => .{ .get = .{ .link = link.retain(), .id = command.id } },
            .set => .{ .set = .{ .reply = .{ .link = link.retain(), .id = command.id }, .cookies_json = owned_json.? } },
            .clear => .{ .clear = .{ .link = link.retain(), .id = command.id } },
        },
    };
    // A Browser that is gone drops the task, which answers.
    _ = side.host.post(task, CookieTask.run, CookieTask.drop);
}

/// One Storage cookie command, run on its context's Browser thread.
const CookieTask = struct {
    side: *browser_side.BrowserSide,
    op: Op,

    const Op = union(enum) {
        get: dispatch.Reply(GetCookies),
        set: struct { reply: dispatch.Reply(SetCookies), cookies_json: []u8 },
        clear: dispatch.Reply(ClearCookies),
    };

    fn run(context: ?*anyopaque, b: *host_bridge.Browser) void {
        const task: *CookieTask = @ptrCast(@alignCast(context.?));
        const side = task.side;
        defer side.release();
        defer task.free();
        answerWith(b.cookie_jar, task.op, side.allocator);
    }

    /// `op` answered from `jar`: the Browser's, on its thread, or a context's
    /// Profile's once its renderer ended (on the devtools thread). The
    /// replies are `op`'s; its cookies' JSON stays its caller's.
    fn answerWith(jar: *cookiestore.CookieJar, op: Op, allocator: std.mem.Allocator) void {
        var arena_state = std.heap.ArenaAllocator.init(allocator);
        defer arena_state.deinit();
        const arena = arena_state.allocator();
        switch (op) {
            // StorageHandler::GetCookies: every cookie (GetAllCookies).
            .get => |reply| {
                const all = cookies.all(arena, jar) catch return reply.fail(.internal_error, "Out of memory");
                reply.ok(.{ .cookies = all });
            },
            // StorageHandler::SetCookies: NetworkHandler::SetCookies' steps.
            .set => |set| {
                const params = std.json.parseFromSliceLeaky([]const cookies.Param, arena, set.cookies_json, .{ .ignore_unknown_fields = true }) catch
                    return set.reply.fail(.internal_error, "Internal error");
                const now_ms: i64 = @intCast(@divFloor(platform.wallNow().ns_since_epoch, std.time.ns_per_ms));
                const accepted = cookies.setAll(arena, jar, params, now_ms) catch return set.reply.fail(.internal_error, "Out of memory");
                if (!accepted) return set.reply.fail(.invalid_params, "Invalid cookie fields");
                set.reply.ok(.{});
            },
            // StorageHandler::ClearCookies: every cookie deleted.
            .clear => |reply| {
                cookies.clear(jar);
                reply.ok(.{});
            },
        }
    }

    /// The Browser ended before the task ran: an internal error, as
    /// Chrome's for a context with no storage partition.
    fn drop(context: ?*anyopaque) void {
        const task: *CookieTask = @ptrCast(@alignCast(context.?));
        switch (task.op) {
            .get => |reply| reply.fail(.internal_error, "Internal error"),
            .set => |set| set.reply.fail(.internal_error, "Internal error"),
            .clear => |reply| reply.fail(.internal_error, "Internal error"),
        }
        const side = task.side;
        task.free();
        side.release();
    }

    fn free(task: *CookieTask) void {
        const allocator = task.side.allocator;
        switch (task.op) {
            .set => |set| allocator.free(set.cookies_json),
            else => {},
        }
        allocator.destroy(task);
    }
};
