//! The user agent override a request sends: the reader fetch's
//! http_fetch.userAgentOverrideOf asks (lane cdpt's hook; fetch sits below
//! HTML and cannot read a tab), installed once at process start. A Window
//! client's tab's override is read live from its top-level traversable
//! (html_core.window.host_overrides, which CDP's Emulation and Network
//! setUserAgentOverride and WebDriver BiDi's emulation set) - Chrome applies
//! the tab's override to each request the page makes
//! (content/browser/devtools/protocol/emulation_handler.cc ApplyOverrides,
//! Blink's InspectorEmulationAgent::PrepareRequest). A dedicated worker's
//! requests send the copy it took as it was made (html.worker_host:
//! DedicatedWorker::CreateGlobalScopeCreationParams copies the owner's user
//! agent, WorkerFetchContext::PrepareRequest sends it). Lane cdph.

const std = @import("std");
const runtime = @import("runtime");
const dom = @import("dom");
const http_fetch = @import("fetch").algorithms.http_fetch;
const worker_host = @import("worker_host.zig");

/// Install the reader, once, at process start (src/browser/process.zig).
pub fn installHooks() void {
    http_fetch.installUserAgentOverrideReader(&read);
}

/// The override for a request whose client is `client`: a Window (its
/// traversable for user prompts stands in for it) or a worker global (the
/// request's user agent client). On the client's thread; the strings are
/// BORROWED for the request's step.
fn read(client: *anyopaque) http_fetch.UserAgentOverride {
    const global: *runtime.Instance = @ptrCast(@alignCast(client));
    if (std.mem.eql(u8, global.vtable.name, "Window")) {
        const bc = dom.browser_state.browsingContextOf(global) orelse return .{};
        const overrides = &bc.getTop().host_overrides;
        return .{
            .user_agent = overrides.user_agent,
            .user_agent_metadata = overrides.user_agent_metadata,
            .accept_language = overrides.accept_language,
            .extra_headers = overrides.extra_headers,
            .network_rules = overrides.network_rules,
            .traversable = bc.getTop().id,
        };
    }
    // A worker's requests carry the user agent copy it was made with, and
    // not the tab's Accept-Language or extra headers (integrator ruling,
    // 2026-11-28: CDP behaviour, Chrome the only shipper). Probe, lane
    // netnav2 2026-11-28 (tmp/netnav2/probe/cdp_nested.mjs, Chrome
    // 157.0.8103.51 headless, the tab at NestedUA/1.0 + fr-FR + an extra
    // header): the dedicated worker's and the nested worker's fetch() both
    // sent `User-Agent: NestedUA/1.0`, `Accept-Language: en-US,en;q=0.9` (the
    // default) and no extra header. The copy carries no Accept-Language: the
    // worker's navigator.languages is the platform's list too, as Chrome's is
    // ([en-US, en] under acceptLanguage fr-FR,de; ruling smalls5-1,
    // impls/NavigatorLanguage.zig).
    //
    // Its own DevTools sessions' overrides (CDP worker targets, GH #87,
    // batch F3b): a worker session's Network.setUserAgentOverride or
    // Emulation.setUserAgentOverride replaces the user agent its requests
    // send, and its extra headers and request rules apply, while its
    // navigator keeps the copy (Chrome for Testing 157 raw-CDP probes,
    // tmp/probes/cdpworker1/result-chrome-1.txt and result-chrome-3.txt;
    // lane mcp4's tmp/probes/mcp4-workers/result-3.txt).
    const overrides = worker_host.requestOverridesOfRealm(global.ctx) orelse return .{};
    return .{
        .user_agent = overrides.devtools.user_agent orelse overrides.creation.user_agent,
        .extra_headers = overrides.devtools.extra_headers,
        .network_rules = overrides.devtools.network_rules,
    };
}

/// The override of the tab `navigable` is in - its top-level traversable's
/// - for a navigation's request to copy as it is made
/// (InternalRequest.setOverrideSnapshot; Chrome applies DevTools overrides
/// to a navigation once, at its start, keyed by its frame:
/// devtools_instrumentation.cc ApplyNetworkRequestOverrides) - and the
/// tab's id, which is that request's traversable for user prompts (HTML
/// "create navigation params by fetching" step 3: "navigable's top-level
/// traversable"). BORROWED until the tab's overrides next change; on the
/// navigable's thread.
pub fn ofNavigable(navigable: *dom.browser_state.BrowsingContext) http_fetch.UserAgentOverride {
    const overrides = &navigable.getTop().host_overrides;
    return .{
        .user_agent = overrides.user_agent,
        .user_agent_metadata = overrides.user_agent_metadata,
        .accept_language = overrides.accept_language,
        .extra_headers = overrides.extra_headers,
        .network_rules = overrides.network_rules,
        .traversable = navigable.getTop().id,
    };
}

/// The override a worker's script request, made now on `realm`'s thread (its
/// outside settings) and fetched on the worker's, copies: a Window's tab's -
/// Chrome applies DevTools' overrides to a frame's worker's main script
/// (devtools_instrumentation.cc OnWorkerMainScriptRequestWillBeSent) - and
/// none for a worker realm: Chrome sends a nested worker's main script with
/// its default User-Agent, no Accept-Language override and none of the tab's
/// extra headers, whatever the tab's overrides are, while that worker's own
/// requests carry its creator's copy of the user agent (worker_host
/// ownerUserAgentOverride). Probe, lane netnav2 2026-11-28 (tmp/netnav2/probe
/// cdp_probe.mjs and cdp_nested.mjs; Chrome 157.0.8103.51 headless, a page
/// session alone, with Target.setAutoAttach, and with the overrides also
/// sent to each worker session): outer-worker.js carried NestedUA/1.0,
/// fr-FR and the extra header; nested-worker-1.js the default UA and
/// Accept-Language and no extra header, before and after the tab's
/// overrides changed; the nested worker's fetch() carried NestedUA/1.0.
/// BORROWED, as `ofNavigable`; on `realm`'s thread.
pub fn ofRealm(realm: runtime.Context) http_fetch.UserAgentOverride {
    const record = realm.getRealm() orelse return .{};
    const global: *runtime.Instance = @ptrCast(@alignCast(record.global_object orelse return .{}));
    if (!std.mem.eql(u8, global.vtable.name, "Window")) return .{};
    const bc = dom.browser_state.browsingContextOf(global) orelse return .{};
    return ofNavigable(bc);
}
