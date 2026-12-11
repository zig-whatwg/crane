//! HTML's agent clusters (8.1.2.1 "Integration with the JavaScript agent
//! cluster formalism"), as the engine reads them: engine.HostHooks.agentClusterOf,
//! the key a value bound to its agent cluster - a WebAssembly.Module
//! (WebAssembly Web API section 3) - is serialized with and checked against
//! when it is deserialized.
//!
//! Crane runs every Window realm of a Browser in one engine agent and each
//! worker in an agent of its own, so a cluster is a property of the realm:
//!
//! - A Window realm: "obtain a similar-origin window agent" keys its cluster
//!   in its browsing context group's agent cluster map (`BrowsingContext.
//!   getTop().virtual_group_id`) by the site of its document's origin ("obtain
//!   a site": the origin itself when it is opaque, else its scheme and its
//!   host's registrable domain, or the host when it has none), and by its
//!   origin when the cluster is origin-keyed - as window.originAgentCluster
//!   answers: the first document of that origin in the browsing context group
//!   asked for it with `Origin-Agent-Cluster: ?1` in a secure context (the
//!   group's historical agent cluster key map, dom.agent_cluster_keys), or the
//!   group is cross-origin isolated. Same-site documents in the same browsing
//!   context group that are not origin-keyed share a cluster, so
//!   document.domain - which never moves a document to another cluster - plays
//!   no part, and a same-site cross-origin frame can receive a module; same-
//!   origin documents in distinct browsing context groups (e.g. a noopener
//!   popup or a COOP-switched tab) are in distinct clusters.
//! - A shared worker's (and a service worker's) realm: "obtain a
//!   worker/worklet agent" with isTopLevel true makes a new cluster - its
//!   agent's own.
//! - A dedicated worker's realm: its owner's cluster, which the worker host
//!   records on the worker agent's AgentHost when it obtains the agent; 0
//!   (no cluster known: nothing is checked) until it does.
//!
//! Stated gap: an opaque origin's cluster is its global's own, so two
//! documents sharing one opaque origin count as two.
//!
//! Spec: https://html.spec.whatwg.org/multipage/webappapis.html#obtain-similar-origin-window-agent
//! Spec: https://html.spec.whatwg.org/multipage/webappapis.html#obtain-a-worker/worklet-agent
//! Spec: https://html.spec.whatwg.org/multipage/browsers.html#obtain-a-site

const std = @import("std");
const runtime = @import("runtime");
const engine = @import("engine");
const dom = @import("dom");
const url = @import("url");
const interfaces = @import("interfaces");

const AgentHost = @import("html_core").agent_host.AgentHost;

/// engine.HostHooks.agentClusterOf for the agents Crane makes - the window
/// agent's (its `host` the Browser's AgentHost) and every worker agent's (its
/// worker host's AgentHost): `realm`'s agent cluster key, never 0 when one is
/// known.
pub fn agentClusterOf(host: ?*anyopaque, realm: runtime.Context) u64 {
    const record = realm.getRealm() orelse return 0;
    const global: *runtime.Instance = @ptrCast(@alignCast(record.global_object orelse return 0));
    const kind = global.vtable.name;
    if (std.mem.eql(u8, kind, "Window")) return windowAgentCluster(global);
    // isTopLevel: a new agent cluster, the worker agent's own.
    if (std.mem.eql(u8, kind, "SharedWorkerGlobalScope") or std.mem.eql(u8, kind, "ServiceWorkerGlobalScope")) {
        const agent: usize = @intFromPtr(realm.agent orelse return 0);
        return keyOf("agent", std.mem.asBytes(&agent));
    }
    // A dedicated worker: its owner's, as the worker host recorded it.
    if (std.mem.eql(u8, kind, "DedicatedWorkerGlobalScope")) {
        const agent_host: *const AgentHost = @ptrCast(@alignCast(host orelse return 0));
        return agent_host.agent_cluster;
    }
    return 0;
}

/// HTML's cross-origin isolated capability of the relevant settings object.
pub fn crossOriginIsolatedCapability(_: ?*anyopaque, realm: runtime.Context) bool {
    const record = realm.getRealm() orelse return false;
    const global: *runtime.Instance = @ptrCast(@alignCast(record.global_object orelse return false));
    const settings = dom.global_settings.of(global) orelse return false;
    return settings.cross_origin_isolated(global);
}

/// Whether the agent cluster of `realm`'s agent has a cross-origin isolation
/// mode other than "none" ("logical" or "concrete") - what HTML "create a new
/// realm" step 5 reads for a realm made in that cluster
/// (engine.WindowRealmOptions.agent_cluster_cross_origin_isolated):
///
/// - a Window realm: its browsing context group's mode, which "obtain a
///   similar-origin window agent" step 6.2 gives each agent cluster it makes
///   (BrowsingContext.cross_origin_isolation_mode: a group switch to a
///   "same-origin-plus-COEP" response sets it before the new document's
///   realm is made);
/// - a worker realm: the cluster its worker host recorded on the agent's
///   AgentHost when it obtained the agent.
///
/// A worklet's cluster is its owner's: its host asks for the owner's realm.
///
/// Not the cross-origin isolated capability (`crossOriginIsolatedCapability`),
/// which a "concrete" mode grants only with the permissions policy's
/// "cross-origin-isolated" feature. False when nothing is known.
pub fn crossOriginIsolationMode(realm: runtime.Context) bool {
    const record = realm.getRealm() orelse return false;
    const global: *runtime.Instance = @ptrCast(@alignCast(record.global_object orelse return false));
    if (std.mem.eql(u8, global.vtable.name, "Window")) {
        const browsing_context = dom.browser_state.browsingContextOf(global) orelse return false;
        return browsing_context.groupIsCrossOriginIsolated();
    }
    const agent_host: *const AgentHost = @import("dom").agent_hosts.ofOwnAgent(realm) orelse return false;
    return agent_host.agent_cluster_cross_origin_isolated;
}

/// `realm`'s agent cluster key, as its agent's hook answers it - what the
/// worker host records for a dedicated worker it makes on its owner's thread
/// ("obtain a worker/worklet agent" step 3: the owner's agent cluster). 0
/// when none is known.
pub fn ofRealm(realm: runtime.Context) u64 {
    if (realm.agent == null) return 0;
    return agentClusterOf(@import("dom").agent_hosts.ofOwnAgent(realm), realm);
}

/// A Window's agent cluster: keyed in its browsing context group's agent
/// cluster map (`virtual_group_id`) by its document's origin's site, or by the
/// origin when the cluster is origin-keyed ("obtain a similar-origin window
/// agent" steps 1-6), as window.originAgentCluster answers.
fn windowAgentCluster(global: *runtime.Instance) u64 {
    const settings = dom.global_settings.of(global) orelse return 0;
    const allocator = global.ctx.allocator;
    const origin = settings.origin(global) catch return 0;
    defer allocator.free(origin);
    // An opaque origin is its own site ("obtain a site" step 1): no other
    // origin is equal to it.
    if (origin.len == 0 or std.mem.eql(u8, origin, "null")) {
        const id: usize = @intFromPtr(global);
        return keyOf("opaque", std.mem.asBytes(&id));
    }
    // Step 1: Let agentClusterMap be browsingContextGroup's agent cluster map.
    // Two same-origin windows in different browsing context groups (e.g. a
    // noopener popup or a COOP-switched tab) belong to distinct agent clusters.
    const group: u64 = if (dom.browser_state.browsingContextOf(global)) |bc| bc.getTop().virtual_group_id else 0;
    if (interfaces.Window.get_originAgentCluster(global) catch false) return keyOfInGroup("origin", group, origin);
    const site = siteOf(allocator, origin) catch return keyOfInGroup("origin", group, origin);
    defer allocator.free(site);
    return keyOfInGroup("site", group, site);
}

/// HTML "obtain a similar-origin window agent" steps 1-6 for a Window realm
/// about to be made (engine.WindowRealmOptions.agent_cluster): the key of
/// the agent cluster its window agent is in - the same key
/// `windowAgentCluster` reads back from the realm once it exists - from what
/// the realm's maker knows before it: the realm's browsing context group
/// (`group`, its top-level browsing context's `virtual_group_id`), whether
/// that group is cross-origin isolated, and the origin of the document the
/// realm is made for (serialized; null or "null" for an opaque one).
///
/// Window realms made with one key share their window agent's microtask
/// queue; realms with different keys can never reach each other
/// synchronously (cross-site, or cross-origin with the cluster origin-keyed
/// so document.domain cannot join them, or in another browsing context
/// group), so their queues are apart. 0 - the realm's parent's or creator's
/// queue, else the engine agent's own - for an opaque origin, whose realm may
/// share that origin with its creator (an about:blank frame of a sandboxed
/// document), and when the site cannot be obtained: sharing a queue never
/// misorders microtasks, splitting one between realms that can reach each
/// other would.
pub fn windowAgentKey(allocator: std.mem.Allocator, scope: ?*runtime.BrowserScope, group: u64, origin: ?[]const u8, cross_origin_isolated: bool) u64 {
    const serialized = origin orelse return 0;
    if (serialized.len == 0 or std.mem.eql(u8, serialized, "null")) return 0;
    // Steps 2-4: keyed by the origin when the group's historical agent
    // cluster key map says so, or the group is cross-origin isolated.
    if (dom.agent_cluster_keys.isOriginKeyed(scope, group, serialized, cross_origin_isolated)) return keyOfInGroup("origin", group, serialized);
    // Else by its site ("obtain a site").
    const site = siteOf(allocator, serialized) catch return 0;
    defer allocator.free(site);
    return keyOfInGroup("site", group, site);
}

/// HTML "obtain a site" for a tuple origin, serialized as `origin`
/// ("scheme://host[:port]"): "scheme://registrable-domain", or
/// "scheme://host" when the host has no registrable domain (an IP address,
/// `localhost`, a public suffix). OWNED.
pub fn siteOf(allocator: std.mem.Allocator, origin: []const u8) ![]u8 {
    const separator = std.mem.indexOf(u8, origin, "://") orelse return error.InvalidOrigin;
    const scheme = origin[0..separator];
    const authority = origin[separator + 3 ..];
    // The port is not part of a site. An IPv6 host is bracketed, and its
    // colons are its own.
    const host_end = if (authority.len > 0 and authority[0] == '[')
        (std.mem.indexOfScalar(u8, authority, ']') orelse return error.InvalidOrigin) + 1
    else
        std.mem.indexOfScalar(u8, authority, ':') orelse authority.len;
    const host_string = authority[0..host_end];
    // 2-3. The host's registrable domain, else the host.
    const host = url.host_parser.parseHost(allocator, host_string, false, null) catch return error.InvalidOrigin;
    defer host.deinit(allocator);
    const registrable = try url.public_suffix.getRegistrableDomain(allocator, host);
    defer if (registrable) |r| allocator.free(r);
    return std.fmt.allocPrint(allocator, "{s}://{s}", .{ scheme, registrable orelse host_string });
}

/// A key for the agent cluster named by `kind` and `name`: equal names of one
/// kind are one cluster. Never 0, which means "no cluster known".
fn keyOf(comptime kind: []const u8, name: []const u8) u64 {
    var hasher = std.hash.Wyhash.init(0);
    hasher.update(kind);
    hasher.update(&.{0});
    hasher.update(name);
    const key = hasher.final();
    return if (key == 0) 1 else key;
}

/// A key for the agent cluster named by `kind` and `name` inside browsing
/// context group `group`: equal names of one kind in one group are one
/// cluster; distinct groups never collide. Never 0.
fn keyOfInGroup(comptime kind: []const u8, group: u64, name: []const u8) u64 {
    var hasher = std.hash.Wyhash.init(0);
    hasher.update(kind);
    hasher.update(&.{0});
    hasher.update(std.mem.asBytes(&group));
    hasher.update(&.{0});
    hasher.update(name);
    const key = hasher.final();
    return if (key == 0) 1 else key;
}

/// The key a site's agent cluster has in group 0 - what two same-site Window
/// realms in one group share. For tests.
pub fn siteKey(site: []const u8) u64 {
    return keyOfInGroup("site", 0, site);
}

/// The key a site's agent cluster has in browsing context group `group`.
/// For tests.
pub fn groupSiteKey(group: u64, site: []const u8) u64 {
    return keyOfInGroup("site", group, site);
}
