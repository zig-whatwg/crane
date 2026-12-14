//! The Inspector domain on page sessions (lane cdph, P4; design 1.4 "O"):
//! enabled per session, as Vitest's browser mode asks. Its targetCrashed is
//! the server's, sent when a tab's renderer - its Browser - crashed (GH #418;
//! Server.rendererCrashed), and a crashed tab's Inspector.enable is answered
//! there too. Its detached is not sent: a session's detach is Target's
//! (Target.detachedFromTarget).

const PageSession = @import("../page_session.zig").PageSession;
const protocol = @import("../protocol/root.zig");
const I = protocol.Inspector;

/// Per-session state of the domain.
pub const State = struct {
    enabled: bool = false,
};

pub fn enable(session: *PageSession, params: I.enable.Params) !I.enable.Result {
    _ = params;
    session.states.Inspector.enabled = true;
    return .{};
}

pub fn disable(session: *PageSession, params: I.disable.Params) !I.disable.Result {
    _ = params;
    session.states.Inspector.enabled = false;
    return .{};
}

// ============================================================================
// Across a renderer's crash (GH #420; page_domains.Carried)
// ============================================================================

/// Whether the domain was enabled (the agent's state, restored).
pub const Carry = struct { enabled: bool = false };

pub fn carryOut(session: *PageSession, carry: *Carry) void {
    carry.enabled = session.states.Inspector.enabled;
}

pub fn carryIn(session: *PageSession, carry: *Carry) void {
    session.states.Inspector.enabled = carry.enabled;
}
