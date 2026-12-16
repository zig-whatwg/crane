//! The handler modules of page sessions, by domain, and their per-session
//! state (src/devtools/README.md).
//!
//! A domain is served on page sessions when it is listed here; Browser and
//! Target are the devtools thread's (browser_target.zig) for every session.
//! Adding a domain: its module in this directory, a line in `Handlers`, a
//! field in `States`.

pub const Handlers = struct {
    pub const Page = @import("page.zig");
    pub const Runtime = @import("runtime.zig");
    pub const DOM = @import("dom.zig");
    pub const DOMDebugger = @import("dom_debugger.zig");
    pub const DOMSnapshot = @import("dom_snapshot.zig");
    pub const CSS = @import("css.zig");
    pub const Emulation = @import("emulation.zig");
    pub const Log = @import("log.zig");
    pub const Inspector = @import("inspector.zig");
    pub const Performance = @import("performance.zig");
    pub const Audits = @import("audits.zig");
    pub const Debugger = @import("debugger.zig");
    pub const Profiler = @import("profiler.zig");
    pub const HeapProfiler = @import("heap_profiler.zig");
    pub const Input = @import("input.zig");
    pub const Network = @import("network.zig");
    pub const Fetch = @import("fetch.zig");
    pub const Security = @import("security.zig");
    pub const Accessibility = @import("accessibility.zig");
    pub const WebAuthn = @import("webauthn.zig");
    /// Crane's private, in-process-only method for its MCP server's
    /// get_page_markdown (GitHub #465, [ruling md1-1]).
    pub const Crane = @import("crane_content.zig");
};

/// What a page session keeps of its state across its renderer's crash (GH
/// #420), one field per domain that declares a `Carry`: Chrome keeps a
/// DevTools session's state in the browser process (its browser-side
/// handlers, and the renderer's state cookie, devtools_session.cc
/// session_state_cookie_) and a crashed tab's reload restores it on the new
/// renderer (each agent's Restore()). Each domain's `carryOut(session,
/// *Carry)` fills its field on the crashed Browser's thread, before the
/// session's end - whatever of it lives in the Browser (an override on the
/// tab, a subscription's settings) copied into the session's memory - and
/// its `carryIn(session, *Carry)` re-applies it on the new Browser, once the
/// session attached there; `freeCarry(allocator, *Carry)` frees what is
/// left. Plain data only: nothing of the crashed Browser's heap.
pub const Carried = struct {
    Page: CarryOf(Handlers.Page) = .{},
    Runtime: CarryOf(Handlers.Runtime) = .{},
    DOM: CarryOf(Handlers.DOM) = .{},
    DOMSnapshot: CarryOf(Handlers.DOMSnapshot) = .{},
    CSS: CarryOf(Handlers.CSS) = .{},
    Emulation: CarryOf(Handlers.Emulation) = .{},
    Log: CarryOf(Handlers.Log) = .{},
    Inspector: CarryOf(Handlers.Inspector) = .{},
    Performance: CarryOf(Handlers.Performance) = .{},
    Audits: CarryOf(Handlers.Audits) = .{},
    Network: CarryOf(Handlers.Network) = .{},
    Fetch: CarryOf(Handlers.Fetch) = .{},
    Security: CarryOf(Handlers.Security) = .{},
    Accessibility: CarryOf(Handlers.Accessibility) = .{},
    WebAuthn: CarryOf(Handlers.WebAuthn) = .{},
};

fn CarryOf(comptime H: type) type {
    // hasdecl: H is one of `Handlers`' modules; a domain that keeps
    // something across a crash declares `pub const Carry`.
    return if (@hasDecl(H, "Carry")) H.Carry else struct {};
}

/// One field per domain: `session.states.Page`.
pub const States = struct {
    Page: Handlers.Page.State = .{},
    Runtime: Handlers.Runtime.State = .{},
    DOM: Handlers.DOM.State = .{},
    DOMDebugger: Handlers.DOMDebugger.State = .{},
    DOMSnapshot: Handlers.DOMSnapshot.State = .{},
    CSS: Handlers.CSS.State = .{},
    Emulation: Handlers.Emulation.State = .{},
    Log: Handlers.Log.State = .{},
    Inspector: Handlers.Inspector.State = .{},
    Performance: Handlers.Performance.State = .{},
    Audits: Handlers.Audits.State = .{},
    Debugger: Handlers.Debugger.State = .{},
    Profiler: Handlers.Profiler.State = .{},
    HeapProfiler: Handlers.HeapProfiler.State = .{},
    Input: Handlers.Input.State = .{},
    Network: Handlers.Network.State = .{},
    Fetch: Handlers.Fetch.State = .{},
    Security: Handlers.Security.State = .{},
    Accessibility: Handlers.Accessibility.State = .{},
    WebAuthn: Handlers.WebAuthn.State = .{},
};
