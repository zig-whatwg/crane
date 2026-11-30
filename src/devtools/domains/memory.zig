//! The Memory domain's browser-side command, on the devtools thread (lane
//! mempress1): Memory.simulatePressureNotification.
//!
//! Chrome answers it in the browser process for every session that has its
//! MemoryHandler - the browser session and every frame's
//! (content/browser/devtools/browser_devtools_agent_host.cc and
//! render_frame_devtools_agent_host.cc, each AttachSession;
//! protocol_config.json lists the command browser-side), Chromium
//! 157.0.8103.78 (4b3d0dabb825),
//! content/browser/devtools/protocol/memory_handler.cc
//! MemoryHandler::SimulatePressureNotification:
//!   1. "moderate" is base::MEMORY_PRESSURE_LEVEL_MODERATE and "critical"
//!      MEMORY_PRESSURE_LEVEL_CRITICAL; any other string is answered
//!      InvalidParams "Invalid memory pressure level '<level>'" (the
//!      handler's own check: the protocol's PressureLevel is a string enum,
//!      which crdtp does not check);
//!   2. base::MemoryPressureListener::SimulatePressureNotification(level),
//!      "in the browser process": every listener of the process hears it;
//!   3. Success - an empty result, answered once the process's listeners
//!      were told, never after what they then do.
//! The algorithm is reproduced; no code is copied (BSD-3-Clause).
//!
//! Crane's process is Chrome's browser and renderer in one, as in Chrome's
//! single-process configuration, where the renderer's listeners are in the
//! process's own registry (base/memory/memory_pressure_listener_registry.cc;
//! content/common/memory_coordinator/memory_pressure_listener_policy.cc: "Only
//! target consumers in the local process"). So step 2 is every Browser the
//! remote end serves told through Browser.notifyMemoryPressure - the
//! platform's own memory-pressure event (src/browser/platform_events.zig),
//! which a desktop Chrome renderer never gets from this command (Chrome
//! forwards the browser's level to a renderer on Android and CastOS only:
//! content/browser/renderer_host/render_process_host_impl.cc
//! RenderProcessHostImpl::OnMemoryPressure). Chrome's two levels are the
//! platform's: moderate is its `warning` - what Chrome's own monitor makes of
//! the OS's warning (components/memory_pressure/
//! system_memory_pressure_evaluator_mac.cc: DISPATCH_MEMORYPRESSURE_WARN is
//! MEMORY_PRESSURE_LEVEL_MODERATE, CRITICAL is CRITICAL) - and critical its
//! `critical`. What a Browser does at each is platform_events.zig's.
//!
//! Chrome's answers, read by a raw CDP probe of headless Chrome for Testing
//! 157.0.8103.78 in each attach mode (lane mempress1, 2026-11-30;
//! wpt-results/lanes/mempress1/evidence/chrome157-memory-probe.*;
//! tests/devtools/mempress1_memory_pressure_cdp_test.zig pins them): the
//! browser session, a flat page session and /devtools/page/<id> alike; a
//! flat tab-target session answers "wasn't found" (Chrome's tab target has
//! no MemoryHandler).
//!
//! The other Memory commands Chrome answers in the browser
//! (getBrowserSamplingProfile, setPressureNotificationsSuppressed,
//! prepareForLeakDetection, getDOMCountersForLeakDetection) and the
//! renderer's (getDOMCounters, forciblyPurgeJavaScriptMemory, the sampling
//! profile) are not Crane's yet: they answer "'<method>' wasn't found".
//! forciblyPurgeJavaScriptMemory simulates an OOM intervention - Blink
//! detaches every frame's window proxies (inspector_memory_agent.cc,
//! LocalFrame::ForciblyPurgeV8Memory) - and no client in use sends it.

const std = @import("std");
const platform = @import("platform");
const dispatch = @import("../dispatch.zig");
const json_rpc = @import("../json_rpc.zig");
const targets = @import("../targets.zig");
const host_bridge = @import("../host_bridge.zig");
const Session = targets.Session;
const Server = @import("../server.zig").Server;

pub const simulate_pressure_notification = "Memory.simulatePressureNotification";

/// Whether a page session's `method` is answered here, on the devtools
/// thread, rather than by the page's agent: what Chrome's browser-side
/// MemoryHandler answers and Crane implements.
pub fn answeredOnDevtoolsThread(method: []const u8) bool {
    return std.mem.eql(u8, method, simulate_pressure_notification);
}

/// The levels, as the platform names them: what a posted task carries.
const levels = [_]platform.MemoryPressureLevel{ .warning, .critical };

/// dispatch.zig's raw entry: the command's params are read here, not
/// decoded into a generated type, so that a level the protocol does not
/// name gets Chrome's own answer (the header's step 1). A tab target's
/// session has no MemoryHandler in Chrome (TabDevToolsAgentHost; the probe:
/// "wasn't found"), so it is not taken there.
pub fn dispatchRaw(session: *Session, method: []const u8, raw: []const u8) bool {
    if (!std.mem.eql(u8, method, simulate_pressure_notification)) return false;
    if (session.kind == .tab) return false;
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
    simulatePressureNotification(session, arena, &command);
    return true;
}

/// crdtp's refusals of params that do not deserialize (Chrome 157, the
/// probe): -32602 "Invalid parameters" with what failed as `data`. A STATED
/// DEVIATION ([ruling mempress1-2], main, 2026-11-30): Chrome ends the text
/// with " at position <n>", the byte offset in its CBOR encoding of the
/// params, which Crane does not build; the text is said without it, but for
/// no params at all, where it is always 0. The code and message are
/// Chrome's exactly.
const no_params = "Failed to deserialize params - CBOR: map start expected at position 0";
const level_missing = "Failed to deserialize params.level - BINDINGS: mandatory field missing";
const level_not_a_string = "Failed to deserialize params.level - BINDINGS: string value expected";

fn simulatePressureNotification(session: *Session, arena: std.mem.Allocator, command: *const json_rpc.Command) void {
    // No "params" member (or null, which crdtp takes for none): json_rpc
    // hands an empty object either way, so the message itself says which.
    if (!hasParams(arena, command.raw)) return invalidParams(session, command.id, no_params);
    const level_value = command.params.object.get("level") orelse return invalidParams(session, command.id, level_missing);
    const level_text = switch (level_value) {
        .string => |s| s,
        else => return invalidParams(session, command.id, level_not_a_string),
    };
    // 1.
    const level: usize = if (std.mem.eql(u8, level_text, "moderate"))
        0
    else if (std.mem.eql(u8, level_text, "critical"))
        1
    else {
        const message = std.fmt.allocPrint(arena, "Invalid memory pressure level '{s}'", .{level_text}) catch "Invalid memory pressure level";
        return dispatch.sendError(session.link, command.id, @backingInt(json_rpc.Code.invalid_params), message, null);
    };
    // 2. Every Browser the remote end serves, on its own thread.
    const server: *Server = @ptrCast(@alignCast(session.server));
    for (server.contexts.items) |context| {
        if (context.disposed) continue;
        _ = context.host.post(@ptrCast(@constCast(&levels[level])), notify, dropNothing);
    }
    // 3.
    const message = json_rpc.encodeRawResult(session.link.allocator, command.id, "{}", session.link.sessionId()) catch return;
    session.link.send(message);
}

/// Whether the message has a "params" member that is not null.
fn hasParams(arena: std.mem.Allocator, raw: []const u8) bool {
    const root = std.json.parseFromSliceLeaky(std.json.Value, arena, raw, .{}) catch return false;
    const params = root.object.get("params") orelse return false;
    return params != .null;
}

fn invalidParams(session: *Session, id: i64, data: []const u8) void {
    dispatch.sendError(session.link, id, @backingInt(json_rpc.Code.invalid_params), "Invalid parameters", data);
}

/// On the Browser's thread.
fn notify(context: ?*anyopaque, browser: *host_bridge.Browser) void {
    const level: *const platform.MemoryPressureLevel = @ptrCast(@alignCast(context.?));
    browser.notifyMemoryPressure(level.*);
}

fn dropNothing(_: ?*anyopaque) void {}
