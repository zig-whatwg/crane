//! The fetches of the agent a realm belongs to: its network scheduler and
//! every fetch in flight (fetch.algorithms.AgentFetches), kept on the agent's
//! host (html AgentHost.fetches) and pumped by the agent's event loop - the
//! window agent's, or a worker's on its own thread (docs/instances.md: an
//! agent owns its event loop's state).
//!
//! Every caller that starts a fetch on the event loop - fetch(), XHR,
//! EventSource, script, style sheet, image, frame and media loads, keepalive
//! dispatches - starts it here, on the agent of the realm it fetches for, so
//! that agent's loop is the one that hears it.

const runtime = @import("runtime");
const engine = @import("engine");
const fetch = @import("fetch");
const AgentHost = @import("html_core").agent_host.AgentHost;
const Hook = @import("hook.zig").Hook;

pub const AgentFetches = fetch.algorithms.AgentFetches;

/// The fetches of `realm`'s agent - a ShadowRealm's, its principal realm's
/// agent's. Null for a realm with no agent (an engine-less test's), whose
/// fetch the caller fails as a network error.
pub fn of(realm: runtime.Context) ?*AgentFetches {
    const host: *AgentHost = @import("agent_hosts.zig").of(realm) orelse return null;
    // The agent's engine is the parser of Fetch's opaque-response-safelist
    // check (fetch.algorithms.orb, its step 15; engine.parseTextAsScript and
    // engine.scriptStream*), which fetch cannot import: given the first time
    // a realm reaches its agent's fetches, on the agent's thread, and read by
    // each fetch as it starts. Every fetch of the agent runs while the agent
    // does.
    if (host.fetches.script_parser == null) if (parse_steps.get()) |steps| if (agentOf(realm)) |agent| {
        host.fetches.script_parser = .{ .context = agent, .steps = steps };
    };
    return &host.fetches;
}

/// The steps that parse a source text with an agent's engine -
/// engine.parseTextAsScript and the streaming engine.scriptStream*, the
/// agent given as their context: installed once, at process start, by the
/// process that links an engine (browser/process.zig), so that this module
/// never names the operations itself - a binary that runs no engine (an
/// engine-less test's) links none. None installed: no parser, Fetch's
/// check's stated fallback.
pub const ParseSteps = *const fetch.algorithms.orb.ScriptSteps;

// process-wide: immutable engine parse steps installed at process start, identical for every Browser and thread
var parse_steps: Hook(?ParseSteps) = .init(null);

/// Install the parse steps at process start.
pub fn installParseSteps(steps: ParseSteps) void {
    parse_steps.install(steps);
}

/// Whether the parse steps are installed: what a process that ships checks
/// (Fetch's check never falls back there).
pub fn hasParseSteps() bool {
    return parse_steps.get() != null;
}

/// Whether the installed parse steps stream (a body is parsed as it
/// arrives, so one that never ends is still answered).
pub fn hasStreamingParseSteps() bool {
    const steps = parse_steps.get() orelse return false;
    return steps.streaming != null;
}

/// The agent of `realm` - a ShadowRealm's, its principal realm's agent's.
fn agentOf(realm: runtime.Context) ?*engine.Agent {
    var current: ?runtime.Context = realm;
    while (current) |r| : (current = r.principal_realm) {
        if (r.agent) |agent| return agent;
    }
    return null;
}
