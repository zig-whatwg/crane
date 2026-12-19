//! A Browser's network context: what every request of one Browser - its
//! windows', its frames' and its workers', on whichever thread - shares with
//! the others and with no other Browser's (docs/instances.md: the Browser
//! owns "the HTTP cache and network"). Chromium's name for it:
//! network::NetworkContext, one per profile's storage partition, owning its
//! connection pools, host resolver cache, proxy settings and TLS
//! configuration.
//!
//! It holds:
//! - Fetch 2.6's connection pool, by key (`pools`): a curl share handle -
//!   connections, DNS lookups and TLS sessions - per network partition key
//!   and credentials, which each transfer of the Browser joins by its
//!   request's (`ConnectionKey`) - so the Browser reuses its own
//!   connections and never another Browser's, which would let one profile
//!   observe another's, and one top-level site's or credentials class's
//!   never another's (GH #611);
//! - its options (BrowserConfig): the user agent string - Fetch's
//!   "environment default `User-Agent` value" its requests send and
//!   navigator.userAgent reads -, its proxy, and its TLS options
//!   (accept_insecure_certs, a CA bundle it trusts);
//! - WebSocket's CONNECTING gate (RFC 6455 4.1 step 2: "no more than one
//!   connection in a CONNECTING state" to a host and port - per client, and a
//!   Browser is the client, its workers included);
//! - the HTTP cache (`http_cache`, fetch/cache/http_cache.zig): every
//!   partition's stored responses, in memory, locked by itself - Chromium's
//!   NetworkContext owns its net::HttpCache the same way.
//!
//! A BrowserScope supplement (runtime.BrowserScope; `init(allocator)`,
//! `deinit`), made and `configure`d by Browser.init before any realm exists,
//! reached from a realm through dom.browser_state.networkOf. A request carries
//! its client's (`InternalRequest.network`), as it carries the cookie jar; a
//! request with none - a unit test's - uses the defaults and shares nothing.
//!
//! A Profile's when the Browser shares one (`scope_owner`; lane conc1 B5b,
//! [rulings conc1-31, conc1-33]): every Browser of the Profile - a renderer
//! of one browser context - sends its requests through this one context, as
//! Chrome's renderers of a BrowserContext share its network::NetworkContext:
//! one connection pool, one HTTP cache, one configuration. Profile.create
//! makes it the Profile's (`shareIn`: its trust store reads the Profile's
//! store platform, and Clear-Site-Data clears through the Profile), and each
//! Browser configures it with `configureShared` - the first configures, the
//! others must ask for the same. What stays a Browser's: its DevTools fetch
//! observer (one per installing thread, `setObserver`).
//!
//! Reached from every thread of the Browser - of each of its Profile's
//! Browsers: the options are fixed by `configure` before any request, the
//! pools are made and let go under `mutex` and each share is locked by curl
//! through its lock callbacks, and the gate is under `mutex`.
//!
//! What stays process-wide is curl's global initialization (curl_backend's
//! reference count), which crane.Process holds from its start to its end: a
//! context takes none of it.
//!
//! A connection share is the platform's (src/platform/kit/curl/share.zig):
//! curl's share handle with its own locks, which this context makes on the
//! first transfer of its key that needs it and ends when nothing of it can
//! be reused any more (`Pool`), or with itself - the way the platform
//! protocol's BrowserPlatform will hold the whole network once transfers move
//! behind it (docs/platform-protocol.md 3.3). This file names no curl.

const std = @import("std");
const builtin = @import("builtin");
const TombstoneGuard = @import("infra").tombstones.TombstoneGuard;
const invariant = @import("invariant");
const Allocator = std.mem.Allocator;
const log = std.log.scoped(.network_context);
const backend = @import("backend.zig");
const proxy_rules = @import("proxy_rules.zig");
const platform = @import("platform");
const user_agent = @import("../internal/user_agent.zig");
const Share = @import("kit_curl_share").Share;
const NetworkThread = @import("scheduler.zig").NetworkThread;
const TrustStore = @import("kit_curl_share").trust.Store;
const TrustCollector = @import("kit_curl_share").trust.Collector;
const TrustSource = @import("kit_curl_share").trust.Source;

pub const CertVerifyOptions = backend.CertVerifyOptions;

/// Where a Browser's trust store reads the platform's trust anchors
/// (kit/curl trust.zig `Source`): platform.systemTrustAnchors for
/// `browser` (null: the host's own view). The kit's trust store imports no
/// facade, so its owner reads the platform for it.
pub fn platformTrustSource(browser: ?*platform.BrowserPlatform) TrustSource {
    return .{ .context = browser, .read = readPlatformTrustAnchors };
}

fn readPlatformTrustAnchors(context: ?*anyopaque, allocator: Allocator, collector: *TrustCollector) void {
    const browser: ?*platform.BrowserPlatform = @ptrCast(@alignCast(context));
    platform.systemTrustAnchors(allocator, browser, .{ .context = collector, .add = addPlatformTrustAnchor });
}

fn addPlatformTrustAnchor(context: ?*anyopaque, kind: platform.TrustAnchorKind, der: platform.Bytes) callconv(.c) void {
    const collector: *TrustCollector = @ptrCast(@alignCast(context.?));
    collector.add(switch (kind) {
        .trusted => .trusted,
        .denied => .denied,
    }, der.slice());
}

pub const NetworkContext = struct {
    /// A Profile's when the Browser shares one (runtime.BrowserScope
    /// .ScopeOwner; the header says how its Browsers share it).
    pub const scope_owner = .profile;

    allocator: Allocator,
    /// Guards the pools, the slots and the CONNECTING gate.
    mutex: std.Io.Mutex = .init,
    /// Fetch 2.6's connection pool, by key (`Pool`, `poolKeyOf`): each a
    /// curl share - connections, DNS lookups, TLS sessions - with locks of
    /// its own (kit/curl), made by the first transfer of its key
    /// (`connectionPool`) and let go once idle (`pool_idle_ns`,
    /// `max_idle_pools`). OWNS its pools and their keys.
    pools: std.StringHashMapUnmanaged(*Pool) = .empty,
    /// Its keys come and go with the Browser's top-level sites, for the
    /// Browser's whole life (infra.tombstones).
    pools_guard: TombstoneGuard = .{},
    /// When the idle pools were last looked over (`sweepPools`).
    pools_swept_ns: u64 = 0,
    /// curl could not make a share once (out of memory): said once; each
    /// transfer then opens its own connection.
    share_failed: bool = false,
    /// What `configure` set. OWNED copies.
    tls: CertVerifyOptions = .{},
    /// Security.setIgnoreCertificateErrors' override of `tls`'s checks
    /// ([ruling conc1-31] Q2 (b)): the whole context's - a Profile's, every
    /// Browser of it - as Chrome applies it to its browser context
    /// (content/browser/devtools/protocol/security_handler.cc
    /// SetIgnoreCertificateErrors: the certificate error override of the
    /// network context). Atomic: set on any Browser's thread
    /// (`overrideCertErrors`), read by every request's `certOptions`.
    cert_override: std.atomic.Value(CertOverride) = .init(.configured),
    /// The certificates the Browser's connections verify against: the
    /// platform's trust store (platform.systemTrustAnchors - on macOS the
    /// trust settings domains, so a Keychain root an administrator or a
    /// TLS-inspecting agent installed is trusted and a "Never Trust" one is
    /// not) and `tls.ca_bundle_path`, parsed the first time a connection asks
    /// (kit/curl trust.zig) - once for the Browser, not once per handshake.
    trust: TrustStore,
    /// WebSocket's CONNECTING gate: one holder per host and port.
    connecting: ConnectingGate = .{},
    /// HTTP/1.x connections per destination: at most `max_connections_per_
    /// host` transfers in flight to one scheme, host and port under one
    /// connection key (`connectionGroupOf`), Browser-wide.
    slots: ConnectionSlots = .{},
    /// The user agent string `configure` set (OWNED); null: the default.
    user_agent: ?[]u8 = null,
    /// Where the Browser's requests go (`configure`; OWNED strings).
    proxy: Proxy = .system,
    /// Chrome's proxy retry info (net/proxy_resolution/proxy_retry_info.h,
    /// ProxyResolutionService's proxy_retry_info_map): a proxy of the
    /// `rules` that failed, by its URL (BORROWED from the rules), and the
    /// monotonic time until which it is passed over. Guarded by `mutex`.
    proxy_retry: std.StringHashMapUnmanaged(i128) = .empty,
    /// Browser-owned Fetch permission entries, independently locked.
    preflight_cache: @import("../cors/preflight_cache.zig").PreflightCache,
    /// The Browser's HTTP cache: made by `configure` (BrowserConfig
    /// .http_cache), fixed after, so read on any thread without a lock; the
    /// cache locks itself. Null: none (a context a test makes, or a cap of
    /// 0) - every request bypasses it.
    http_cache: ?*HttpCache = null,
    auth_entries: @import("auth_entries.zig").AuthEntries,
    /// What clears the Browser's site data for a response's
    /// `Clear-Site-Data` header (Clear Site Data 4.2; Chromium's
    /// NetworkContextClient::OnClearSiteData): set by the Browser before any
    /// realm exists - a Profile's by Profile.create (`shareIn`), clearing
    /// for every Browser of it - fixed after, so read on any thread without
    /// a lock. Null: nothing is cleared (a context a test makes).
    site_data: ?SiteDataClearer = null,
    /// Whether a Profile's Browsers share this context (`shareIn`), and so
    /// configure it with `configureShared`.
    shared: bool = false,
    /// Whether `configureShared` configured it, and with what it compares a
    /// later Browser's options: the two `tls` and `http_cache` do not keep
    /// (both guarded by `mutex`).
    shared_configured: bool = false,
    shared_insecure_certs: bool = false,
    shared_http_cache: HttpCacheConfig = .{},
    /// A Profile with a profile directory's (`shareIn`): told once the
    /// first Browser's configuration made the HTTP cache, to give it its
    /// disk level (lane conc1 B5c-1).
    http_cache_attach: ?HttpCacheAttach = null,
    /// The Browser's network thread (scheduler.zig, NetworkThread): every transfer of
    /// the Browser runs on it, its multi handle the one curl drives the
    /// Browser's connections from. Made by the first transfer
    /// (`networkThread`), under `mutex`; ended first in `deinit`.
    network_thread: ?*NetworkThread = null,
    /// Whether making it failed: then every transfer fails as a network
    /// error, and it is not tried again.
    network_thread_failed: bool = false,
    /// The fetch observers (observer.zig): each told of a fetch's progress
    /// and able to hold a request before the network. One per thread that
    /// installed one (`setObserver`): the window thread of each Browser that
    /// uses this context - its DevTools - so one Browser's DevTools hears
    /// its own fetches and never another Browser's of the Profile (lane
    /// conc1 B5b, [ruling conc1-33]). A list of slots, each read on its own
    /// thread ALONE (`observerHere`): a worker's fetch, on its own thread,
    /// reads none (GH #114). Slots are made under `mutex`, published with
    /// release, and freed only by `deinit`; a slot is its thread's while it
    /// holds that thread's id, and only that thread reads its observer or
    /// frees the slot again (`clearObserver`). Null: nobody ever observed.
    observers: std.atomic.Value(?*ObserverSlot) = .init(null),

    pub const SiteDataClearer = @import("../algorithms/clear_site_data.zig").Clearer;
    const Observer = @import("observer.zig").Observer;

    /// One thread's observer (`observers`).
    const ObserverSlot = struct {
        /// The installing thread's id; 0: free, for the next installer.
        thread: std.atomic.Value(u64) = .init(0),
        /// Written while the slot is free (by an installer, under `mutex`)
        /// or by its own thread, always before its id is published.
        observer: Observer = undefined,
        /// The slot made before it; fixed before the slot is published.
        next: ?*ObserverSlot = null,
    };

    /// What Security.setIgnoreCertificateErrors made of the configured
    /// checks (`cert_override`): nothing, none (ignore every certificate
    /// error), or every check on.
    pub const CertOverride = enum(u8) { configured, ignore, verify };

    /// Security.setIgnoreCertificateErrors: `override` from now on, for
    /// every request of every Browser that uses this context. Any thread.
    pub fn overrideCertErrors(self: *NetworkContext, override: CertOverride) void {
        self.cert_override.store(override, .release);
    }

    /// The installing thread (a Browser's window thread): `o` observes this
    /// thread's fetches from now on - in place of the one this thread
    /// installed before, if any. Out of memory only for a thread's first.
    pub fn setObserver(self: *NetworkContext, o: Observer) Allocator.Error!void {
        return self.setObserverOn(currentThreadId(), o);
    }

    /// The installing thread: nobody observes this thread's fetches from
    /// now on; its slot is free for the next installer. Also called at its
    /// Browser's end (Browser.deinit), whatever its DevTools did: the OS
    /// may give its thread's id to a later Browser of the Profile.
    pub fn clearObserver(self: *NetworkContext) void {
        self.clearObserverOn(currentThreadId());
    }

    /// Whether the thread `thread` has an observer installed (tests).
    pub fn observesThread(self: *const NetworkContext, thread: u64) bool {
        return self.slotOf(thread) != null;
    }

    fn setObserverOn(self: *NetworkContext, thread: u64, o: Observer) Allocator.Error!void {
        // Its own slot: only this thread reads its observer.
        if (self.slotOf(thread)) |slot| {
            slot.observer = o;
            return;
        }
        std.Io.Threaded.mutexLockUncancelable(&self.mutex);
        defer std.Io.Threaded.mutexUnlock(&self.mutex);
        const head = self.observers.load(.acquire);
        var it = head;
        while (it) |slot| : (it = slot.next) {
            if (slot.thread.load(.acquire) != 0) continue;
            // A free slot: no thread reads its observer.
            slot.observer = o;
            slot.thread.store(thread, .release);
            return;
        }
        const made = try self.allocator.create(ObserverSlot);
        made.* = .{ .observer = o, .next = head };
        made.thread.store(thread, .release);
        self.observers.store(made, .release);
    }

    fn clearObserverOn(self: *NetworkContext, thread: u64) void {
        if (self.slotOf(thread)) |slot| slot.thread.store(0, .release);
    }

    fn slotOf(self: *const NetworkContext, thread: u64) ?*ObserverSlot {
        if (thread == 0) return null;
        var it = self.observers.load(.acquire);
        while (it) |slot| : (it = slot.next) {
            if (slot.thread.load(.acquire) == thread) return slot;
        }
        return null;
    }

    /// The observer, for a fetch on the thread that installed it; null on
    /// any other thread and with none - without reading `observer`. A
    /// worker's fetch never reaches the Browser's observer: its hooks report
    /// only the window agent's fetches (devtools fetch_observer.sideOf,
    /// decision D10), and a worker that copied it could call a hook after
    /// the observer's owner was freed (GH #114). The design is Chromium's:
    /// DevTools network state is reached only on its own sequence - its
    /// interceptor holds its handler through a base::WeakPtr, dereferenced
    /// only on the sequence that owns it
    /// (content/browser/devtools/devtools_url_loader_interceptor.cc,
    /// protocol/network_handler.cc; Chromium 157.0.8103.78, BSD-3: the
    /// design, not the code). With none ever installed - every WPT and perf
    /// run - one atomic load, no thread id read.
    pub fn observerHere(self: *const NetworkContext) ?*const Observer {
        if (self.observers.load(.acquire) == null) return null;
        const slot = self.slotOf(currentThreadId()) orelse return null;
        return &slot.observer;
    }

    fn currentThreadId() u64 {
        return @intCast(std.Thread.getCurrentId());
    }

    /// The options a Browser gives its network (BrowserConfig).
    pub const Options = struct {
        /// A certificate authority bundle the Browser trusts besides the
        /// system's - the WPT runner's cacert.pem. Copied.
        ca_bundle_path: ?[]const u8 = null,
        /// The Browser's platform state, whose trust store its connections
        /// verify against beside `ca_bundle_path` (systemTrustAnchors).
        /// BORROWED: the Browser's, which outlives its network context. Null
        /// (a context a test makes): the platform's store as the host's own
        /// requests see it.
        platform: ?*platform.BrowserPlatform = null,
        /// The user agent string: the `User-Agent` its requests send and
        /// navigator.userAgent. Null: the default (fetch.internal.user_agent).
        /// Copied.
        user_agent: ?[]const u8 = null,
        /// Where its requests go. Copied.
        proxy: Proxy = .system,
        /// WebDriver's acceptInsecureCerts: certificates are not verified
        /// (neither the chain nor the host name).
        accept_insecure_certs: bool = false,
        /// The HTTP cache's caps; a max_bytes of 0 makes none.
        http_cache: HttpCacheConfig = .{},
    };

    /// Chrome's proxy rules (proxy_rules.zig), for a `rules` configuration.
    pub const ProxyRules = proxy_rules.Rules;

    pub const HttpCache = @import("../cache/http_cache.zig").HttpCache;
    pub const HttpCacheConfig = @import("../cache/http_cache.zig").Config;

    /// An explicit proxy configuration (docs/instances.md: explicit
    /// proxies only for 0.1; a PAC file and auto-detection are refused by
    /// Browser.init). WebDriver's proxyType "system", "direct" and "manual".
    pub const Proxy = union(enum) {
        /// What curl takes from the environment (http_proxy, https_proxy,
        /// no_proxy) - the process's own proxy settings. The default.
        system,
        /// No proxy, whatever the environment says.
        direct,
        /// A proxy per scheme, and the hosts that bypass it.
        manual: Manual,
        /// Chrome's own rules (`--proxy-server`, CDP Target.createBrowserContext
        /// proxyServer/proxyBypassList; proxy_rules.zig): per-scheme ordered
        /// lists with a fallback, and Chrome's bypass rules. In Options
        /// BORROWED (`configure` copies them); in the context OWNED.
        rules: *const proxy_rules.Rules,

        pub const Manual = struct {
            /// For http: and ws: URLs, e.g. "http://proxy.example:8080";
            /// null: such requests go direct.
            http: ?[]const u8 = null,
            /// For https: and wss: URLs; null: they go direct.
            https: ?[]const u8 = null,
            /// Comma-separated hosts that bypass the proxy (curl's NOPROXY).
            no_proxy: ?[]const u8 = null,
        };
    };

    pub fn init(allocator: Allocator) NetworkContext {
        return .{ .allocator = allocator, .preflight_cache = .init(allocator), .auth_entries = .init(allocator), .trust = .init(allocator) };
    }

    /// The end, with the Browser's scope - after every transfer of the
    /// Browser has ended (every agent's scheduler has closed): the share
    /// closes the connections it kept, an HTTP/2 one with a GOAWAY. A
    /// connection closed only by the process exiting ends with a bare FIN,
    /// and WPT's h2 server (:9000) spins a thread forever on each of those.
    pub fn deinit(self: *NetworkContext) void {
        // The network thread first: it drops what it still drives (nothing,
        // once every agent ended its transfers) and its multi handle, before
        // the share and the trust store its connections use go.
        if (self.network_thread) |thread| thread.destroy();
        self.network_thread = null;
        self.network_thread_failed = false;
        // No fetch is left to ask for an observer.
        var slots = self.observers.load(.acquire);
        while (slots) |slot| {
            slots = slot.next;
            self.allocator.destroy(slot);
        }
        self.observers.store(null, .release);
        // The stored responses go now; a body writer still collecting keeps
        // the cache's core until it ends, and stores nothing.
        if (self.http_cache) |cache| cache.close();
        self.http_cache = null;
        self.preflight_cache.deinit();
        self.auth_entries.deinit();
        // Every transfer has ended, so no pool has a user: each share
        // closes the connections it kept.
        var pools = self.pools.valueIterator();
        while (pools.next()) |pool| pool.*.destroy(self.allocator);
        self.pools.deinit(self.allocator);
        self.pools = .empty;
        self.pools_guard = .{};
        self.share_failed = false;
        // After the shares closed the connections they kept: no connection
        // of the Browser reads the chain any more.
        self.trust.deinit();
        self.connecting.deinit(self.allocator);
        self.slots.deinit(self.allocator);
        if (self.tls.ca_bundle_path) |path| self.allocator.free(path);
        self.tls = .{};
        if (self.user_agent) |value| self.allocator.free(value);
        self.user_agent = null;
        self.freeProxy();
    }

    fn freeProxy(self: *NetworkContext) void {
        switch (self.proxy) {
            .manual => |manual| for ([_]?[]const u8{ manual.http, manual.https, manual.no_proxy }) |owned| {
                if (owned) |value| self.allocator.free(value);
            },
            .rules => |rules| {
                const owned: *proxy_rules.Rules = @constCast(rules);
                owned.deinit();
                self.allocator.destroy(owned);
            },
            else => {},
        }
        // The retry info's keys are the rules' strings.
        self.proxy_retry.deinit(self.allocator);
        self.proxy_retry = .empty;
        self.proxy = .system;
    }

    fn dupeOptional(self: *NetworkContext, value: ?[]const u8) Allocator.Error!?[]const u8 {
        return if (value) |v| try self.allocator.dupe(u8, v) else null;
    }

    /// Set the Browser's options, once, before any request.
    pub fn configure(self: *NetworkContext, options: Options) Allocator.Error!void {
        if (options.platform != null or self.trust.source == null) self.trust.source = platformTrustSource(options.platform);
        if (options.ca_bundle_path) |path| {
            const copy = try self.allocator.dupe(u8, path);
            if (self.tls.ca_bundle_path) |old| self.allocator.free(old);
            self.tls.ca_bundle_path = copy;
        }
        if (options.user_agent) |value| {
            const copy = try self.allocator.dupe(u8, value);
            if (self.user_agent) |old| self.allocator.free(old);
            self.user_agent = copy;
        }
        const proxy: Proxy = switch (options.proxy) {
            .system => .system,
            .direct => .direct,
            .manual => |manual| blk: {
                const http = try self.dupeOptional(manual.http);
                errdefer if (http) |v| self.allocator.free(v);
                const https = try self.dupeOptional(manual.https);
                errdefer if (https) |v| self.allocator.free(v);
                const no_proxy = try self.dupeOptional(manual.no_proxy);
                break :blk .{ .manual = .{ .http = http, .https = https, .no_proxy = no_proxy } };
            },
            .rules => |rules| blk: {
                const copy = try self.allocator.create(proxy_rules.Rules);
                errdefer self.allocator.destroy(copy);
                copy.* = try rules.clone(self.allocator);
                break :blk .{ .rules = copy };
            },
        };
        self.freeProxy();
        self.proxy = proxy;
        // acceptInsecureCerts: neither the certificate chain nor the host
        // name is checked (curl's VERIFYPEER and VERIFYHOST off).
        if (options.accept_insecure_certs) {
            self.tls.verify_peer = false;
            self.tls.verify_host = false;
        }
        // The HTTP cache, once, before any request.
        if (self.http_cache == null and options.http_cache.max_bytes > 0) {
            self.http_cache = try HttpCache.create(self.allocator, options.http_cache);
        }
    }

    /// Make this the network context a Profile's Browsers share (lane conc1
    /// B5b): its trust store reads `store` - the Profile's store platform,
    /// which outlives each of them, never a Browser's - and a response's
    /// Clear-Site-Data clears through `site_data`, the Profile's (for every
    /// Browser of it). Profile.create's, before any Browser; each Browser
    /// then configures it with `configureShared`.
    pub fn shareIn(self: *NetworkContext, store: *platform.BrowserPlatform, site_data: SiteDataClearer, http_cache_attach: ?HttpCacheAttach) void {
        self.trust.source = platformTrustSource(store);
        self.site_data = site_data;
        self.http_cache_attach = http_cache_attach;
        self.shared = true;
    }

    /// What `configureShared` tells when it made the HTTP cache.
    pub const HttpCacheAttach = struct {
        context: *anyopaque,
        attach: *const fn (context: *anyopaque, cache: *HttpCache) void,
    };

    /// A Browser of the Profile sharing this context (`shareIn`) configures
    /// it: the first with its options (`configure`), the others only if they
    /// ask for the same - a browser context has one network configuration,
    /// as Chrome's BrowserContext has one network::NetworkContext. A Browser
    /// that asks for another is refused (error.ProfileNetworkDiffers) and
    /// changes nothing: freeing the user agent or the proxy another Browser
    /// reads would be a use after free. `options.platform` is not used: the
    /// trust store reads the Profile's store platform (`shareIn`). Under
    /// `mutex`: Browsers of a Profile start on threads of their own, and none
    /// makes a request before its own call has returned.
    pub fn configureShared(self: *NetworkContext, options: Options) (Allocator.Error || error{ProfileNetworkDiffers})!void {
        std.Io.Threaded.mutexLockUncancelable(&self.mutex);
        defer std.Io.Threaded.mutexUnlock(&self.mutex);
        if (self.shared_configured) {
            if (!self.sameOptions(options)) return error.ProfileNetworkDiffers;
            return;
        }
        var own = options;
        own.platform = null;
        try self.configure(own);
        if (self.http_cache) |cache| if (self.http_cache_attach) |hook| hook.attach(hook.context, cache);
        self.shared_configured = true;
        self.shared_insecure_certs = options.accept_insecure_certs;
        self.shared_http_cache = options.http_cache;
    }

    /// Whether `options` are the ones `configureShared` configured with.
    fn sameOptions(self: *const NetworkContext, options: Options) bool {
        if (!optionalEql(self.tls.ca_bundle_path, options.ca_bundle_path)) return false;
        if (!optionalEql(self.user_agent, options.user_agent)) return false;
        if (self.shared_insecure_certs != options.accept_insecure_certs) return false;
        if (!std.meta.eql(self.shared_http_cache, options.http_cache)) return false;
        return proxyEql(self.proxy, options.proxy);
    }

    fn optionalEql(a: ?[]const u8, b: ?[]const u8) bool {
        if (a == null or b == null) return a == null and b == null;
        return std.mem.eql(u8, a.?, b.?);
    }

    fn proxyEql(a: Proxy, b: Proxy) bool {
        return switch (a) {
            .system => b == .system,
            .direct => b == .direct,
            .manual => |x| switch (b) {
                .manual => |y| optionalEql(x.http, y.http) and optionalEql(x.https, y.https) and optionalEql(x.no_proxy, y.no_proxy),
                else => false,
            },
            // Rules mean what their texts say (proxy_rules.Rules.clone).
            .rules => |x| switch (b) {
                .rules => |y| std.mem.eql(u8, x.proxy_server, y.proxy_server) and std.mem.eql(u8, x.bypass_list, y.bypass_list),
                else => false,
            },
        };
    }

    /// The Browser's user agent string: Fetch's "environment default
    /// `User-Agent` value" for every environment settings object of the
    /// Browser - the `User-Agent` its requests send, navigator.userAgent in
    /// its windows and workers. BORROWED for the Browser's life.
    pub fn userAgent(self: *const NetworkContext) []const u8 {
        return self.user_agent orelse user_agent.default_user_agent;
    }

    /// HTML navigator.appVersion for this Browser's user agent string.
    pub fn appVersion(self: *const NetworkContext) []const u8 {
        return user_agent.appVersionOf(self.userAgent());
    }

    /// The proxy a request to `url` goes through: null for the system's
    /// (curl reads the environment), a proxy with an empty URL for none -
    /// curl's way to say "direct, whatever the environment says". Borrowed
    /// for the Browser's life.
    pub fn proxyFor(self: *const NetworkContext, url: []const u8) ?backend.ProxyConfig {
        return switch (self.proxy) {
            .system => null,
            .direct => .{ .url = "" },
            .manual => |manual| blk: {
                const secure = std.ascii.startsWithIgnoreCase(url, "https:") or std.ascii.startsWithIgnoreCase(url, "wss:");
                const chosen = if (secure) manual.https else manual.http;
                break :blk .{ .url = chosen orelse "", .no_proxy = manual.no_proxy };
            },
            // The URL's list (a bypassed URL's is direct://), its first
            // entry not marked bad - ProxyResolutionService's
            // DeprioritizeBadProxyChains puts the bad ones last, so with every
            // entry bad the first is tried again.
            .rules => |rules| .{ .url = self.firstUsable(rules.listFor(url), null) orelse "" },
        };
    }

    /// The first proxy of `list` (after `after`'s position, when given) not
    /// marked bad now; with none, the first after it, bad or not; null when
    /// `after` was the last.
    fn firstUsable(self: *const NetworkContext, list: []const proxy_rules.Server, after: ?usize) ?[]const u8 {
        const from = if (after) |i| i + 1 else 0;
        if (from >= list.len) return null;
        const now: i128 = platform.monotonicNow().ns;
        const mutex = @constCast(&self.mutex);
        std.Io.Threaded.mutexLockUncancelable(mutex);
        defer std.Io.Threaded.mutexUnlock(mutex);
        for (list[from..]) |server| {
            const bad_until = self.proxy_retry.get(server.url) orelse return server.url;
            if (bad_until <= now) return server.url;
        }
        return list[from].url;
    }

    /// How long a proxy that failed is passed over: Chrome's default retry
    /// delay (net/proxy_resolution/proxy_list.cc, ProxyList::Fallback's
    /// `retry_delay` - five minutes).
    pub const proxy_retry_delay_ns: i128 = 5 * std.time.ns_per_min;

    /// A request to `url` through proxy `failed` (a URL proxyFor gave) could
    /// not connect: the proxy is marked bad for `proxy_retry_delay_ns`
    /// (ProxyRetryInfo) and the next proxy of the URL's list, if any, is the
    /// one to try now (ProxyResolutionService::ReconsiderProxyAfterError ->
    /// ProxyList::Fallback) - "" for direct://. Null: none is left; the error
    /// stands. Only the `rules` configuration has lists.
    pub fn proxyFailed(self: *NetworkContext, url: []const u8, failed: []const u8) ?[]const u8 {
        const rules = switch (self.proxy) {
            .rules => |r| r,
            else => return null,
        };
        const list = rules.listFor(url);
        const at = for (list, 0..) |server, i| {
            if (std.mem.eql(u8, server.url, failed)) break i;
        } else return null;
        if (list[at].scheme != .direct) {
            std.Io.Threaded.mutexLockUncancelable(&self.mutex);
            defer std.Io.Threaded.mutexUnlock(&self.mutex);
            self.proxy_retry.put(self.allocator, list[at].url, @as(i128, platform.monotonicNow().ns) + proxy_retry_delay_ns) catch {};
        }
        return self.firstUsable(list, at);
    }

    /// The certificate options a request of this Browser is verified with.
    pub fn certOptions(self: *NetworkContext) CertVerifyOptions {
        var options = self.tls;
        options.trust = &self.trust;
        switch (self.cert_override.load(.acquire)) {
            .configured => {},
            .ignore => {
                options.verify_peer = false;
                options.verify_host = false;
            },
            .verify => {
                options.verify_peer = true;
                options.verify_host = true;
            },
        }
        return options;
    }

    /// The pool of `key`'s connections a transfer joins (its share's
    /// CURLOPT_SHARE), made on its key's first use; null when curl cannot
    /// make one. The transfer holds it until curl has let go of its handle
    /// (`releaseConnectionPool`). curl's global state is initialized first
    /// (curl_backend's Transfer.create does).
    pub fn connectionPool(self: *NetworkContext, key: ConnectionKey) ?*Pool {
        return self.acquirePoolAt(key, platform.monotonicNow().ns);
    }

    /// A transfer that joined `pool` has been cleaned up (curl_easy_cleanup:
    /// its handle no longer counts on the share).
    pub fn releaseConnectionPool(self: *NetworkContext, pool: *Pool) void {
        self.releasePoolAt(pool, platform.monotonicNow().ns);
    }

    /// How many pools the context keeps, busy and idle (a test's signal).
    pub fn connectionPoolCount(self: *NetworkContext) usize {
        std.Io.Threaded.mutexLockUncancelable(&self.mutex);
        defer std.Io.Threaded.mutexUnlock(&self.mutex);
        return self.pools.count();
    }

    fn acquirePoolAt(self: *NetworkContext, key: ConnectionKey, now_ns: u64) ?*Pool {
        var doomed: ?*Pool = null;
        const pool = pool: {
            std.Io.Threaded.mutexLockUncancelable(&self.mutex);
            defer std.Io.Threaded.mutexUnlock(&self.mutex);
            self.sweepPools(now_ns, &doomed);
            break :pool self.takePool(key);
        };
        // The shares let go close their connections outside the lock: a
        // transfer of another key need not wait for them.
        destroyPools(self.allocator, doomed);
        return pool;
    }

    fn releasePoolAt(self: *NetworkContext, pool: *Pool, now_ns: u64) void {
        var doomed: ?*Pool = null;
        {
            std.Io.Threaded.mutexLockUncancelable(&self.mutex);
            defer std.Io.Threaded.mutexUnlock(&self.mutex);
            invariant.assert(pool.users > 0, @src());
            pool.users -= 1;
            if (pool.users == 0) {
                pool.idle_since_ns = now_ns;
                self.capIdlePools(&doomed);
            }
            self.sweepPools(now_ns, &doomed);
        }
        destroyPools(self.allocator, doomed);
    }

    /// Fetch 2.6 "obtain a connection" step 1.2: "Let connections be a set
    /// of connections in the user agent's connection pool whose key equals
    /// key, origin is same origin with url's origin, and credentials is
    /// credentials." curl matches a connection's origin - scheme, host and
    /// port - in its share (lib/url.c url_match_conn); the key and the
    /// credentials choose the share. So step 1.3 - "If connections is not
    /// empty ..., then return one of connections" - reuses only a connection
    /// of `key`, and step 4.8 appends a new one to `key`'s pool. Under
    /// `mutex`.
    ///
    /// The engines keep the same key, each in its own shape (read
    /// 2026-12-18; measured the same day, wpt-results/lanes/net11/probes/
    /// 611: Chrome 159, Firefox 161 and Safari 27.3 each kept a credentialed
    /// and an anonymous fetch to one host, and two top-level sites' fetches
    /// to one third-party host, on separate connections, and reused one
    /// within a key):
    /// - Chromium keeps one socket pool whose groups are keyed by
    ///   destination, privacy mode (the request's credentials) and
    ///   NetworkAnonymizationKey (net/socket/client_socket_pool.h
    ///   ClientSocketPool::GroupId; partitioned by default in Chrome,
    ///   chrome/app/chrome_main_delegate.cc PartitionByDefault), and keys
    ///   its TLS session cache (net/ssl/ssl_client_session_cache.h Key) and
    ///   host cache (net/base/features.cc
    ///   kSplitHostCacheByNetworkAnonymizationKey) the same way
    ///   (7c3f6fb5ae).
    /// - Gecko keys its connection entries by a hash key with an anonymous
    ///   flag and the origin attributes' partition key (netwerk/protocol/
    ///   http/nsHttpConnectionInfo.cpp BuildHashKey; StoragePrincipalHelper::
    ///   GetOriginAttributesForHttpConnection), and its DNS cache by the
    ///   same suffix (netwerk/dns/nsHostRecord.h nsHostKey; 2161b67e58).
    /// - WebKit gives each credentials class an NSURLSession of its own -
    ///   its own connection cache (NetworkSessionCocoa::
    ///   sessionWrapperForTask, by StoredCredentialsPolicy; 9611764c3c); the
    ///   split by top-level site Safari shows is CFNetwork's, not readable.
    /// libcurl's connection cache has no key of its own to add (url_match_
    /// conn compares the origin and the TLS options), so Crane keeps
    /// WebKit's shape ([ruling net11-2]): a curl share per key, holding the
    /// key's connections, its DNS lookups ("resolve an origin" results "may
    /// be cached. If they are cached, key should be used as part of the
    /// cache key", Fetch 2.5) and its TLS sessions (the note under "obtain a
    /// connection": TLS session identifiers are not reused across
    /// credentials; a shared session cache links a third party across the
    /// sites that embed it - Sy, Burkert, Federrath and Fischer, "Tracking
    /// Users across the Web via TLS Session Resumption", ACSAC 2018).
    fn takePool(self: *NetworkContext, key: ConnectionKey) ?*Pool {
        // Its name, on the stack - a top-level site too long for it (a host
        // of hundreds of bytes) is named on the heap.
        var buffer: [pool_key_buffer]u8 = undefined;
        const heap_name: ?[]u8 = if (poolKeyLen(key) > buffer.len) (self.allocator.alloc(u8, poolKeyLen(key)) catch return null) else null;
        defer if (heap_name) |n| self.allocator.free(n);
        const name = writePoolKey(heap_name orelse &buffer, key);
        if (self.pools.get(name)) |pool| {
            pool.users += 1;
            return pool;
        }
        const share = (Share.create(self.allocator) catch null) orelse {
            // No share: this transfer opens its own connection, which, for
            // every transfer, exhausts sockets after roughly 25 requests.
            if (!self.share_failed) log.warn("no connection share; connections will not be pooled", .{});
            self.share_failed = true;
            return null;
        };
        const pool = self.allocator.create(Pool) catch {
            share.destroy();
            return null;
        };
        const owned = self.allocator.dupe(u8, name) catch {
            share.destroy();
            self.allocator.destroy(pool);
            return null;
        };
        pool.* = .{ .key = owned, .share = share, .users = 1 };
        self.pools_guard.beforeInsert(&self.pools);
        self.pools.put(self.allocator, owned, pool) catch {
            pool.destroy(self.allocator);
            return null;
        };
        return pool;
    }

    /// The idle pools whose connections curl would no longer reuse
    /// (`pool_idle_ns`) go onto `doomed`, out of the map; looked over at
    /// most once a second. Under `mutex`.
    fn sweepPools(self: *NetworkContext, now_ns: u64, doomed: *?*Pool) void {
        if (now_ns -| self.pools_swept_ns < std.time.ns_per_s) return;
        self.pools_swept_ns = now_ns;
        while (true) {
            var it = self.pools.valueIterator();
            const expired = while (it.next()) |pool| {
                if (pool.*.users == 0 and now_ns -| pool.*.idle_since_ns >= pool_idle_ns) break pool.*;
            } else break;
            self.dropPool(expired, doomed);
        }
    }

    /// While more than `max_idle_pools` pools are idle, the one idle the
    /// longest goes onto `doomed`. Under `mutex`.
    fn capIdlePools(self: *NetworkContext, doomed: *?*Pool) void {
        while (true) {
            var idle: usize = 0;
            var oldest: ?*Pool = null;
            var it = self.pools.valueIterator();
            while (it.next()) |pool| {
                if (pool.*.users != 0) continue;
                idle += 1;
                if (oldest == null or pool.*.idle_since_ns < oldest.?.idle_since_ns) oldest = pool.*;
            }
            if (idle <= max_idle_pools) return;
            self.dropPool(oldest.?, doomed);
        }
    }

    /// `pool`, idle, leaves the map for `doomed`. Under `mutex`.
    fn dropPool(self: *NetworkContext, pool: *Pool, doomed: *?*Pool) void {
        if (self.pools.remove(pool.key)) self.pools_guard.noteRemoval(&self.pools);
        pool.next = doomed.*;
        doomed.* = pool;
    }

    fn destroyPools(allocator: Allocator, doomed: ?*Pool) void {
        var next = doomed;
        while (next) |pool| {
            next = pool.next;
            pool.destroy(allocator);
        }
    }

    /// The Browser's network thread, made on first use (curl's global state
    /// initialized first: the caller's); null when it could not be made.
    pub fn networkThread(self: *NetworkContext) ?*NetworkThread {
        std.Io.Threaded.mutexLockUncancelable(&self.mutex);
        defer std.Io.Threaded.mutexUnlock(&self.mutex);
        if (self.network_thread) |thread| return thread;
        if (self.network_thread_failed) return null;
        self.network_thread = NetworkThread.create(self.allocator) catch |err| {
            log.warn("no network thread ({s}): the Browser's transfers fail", .{@errorName(err)});
            self.network_thread_failed = true;
            return null;
        };
        return self.network_thread;
    }

    /// Take `key` (a host and port) for `holder`'s handshake, or report that
    /// another connection's handshake to it is in flight.
    pub fn tryAcquireConnecting(self: *NetworkContext, key: []const u8, holder: *const anyopaque) Allocator.Error!bool {
        std.Io.Threaded.mutexLockUncancelable(&self.mutex);
        defer std.Io.Threaded.mutexUnlock(&self.mutex);
        return self.connecting.tryAcquire(self.allocator, key, holder);
    }

    /// Let go of whatever `holder` holds of the gate.
    pub fn releaseConnecting(self: *NetworkContext, holder: *const anyopaque) void {
        std.Io.Threaded.mutexLockUncancelable(&self.mutex);
        defer std.Io.Threaded.mutexUnlock(&self.mutex);
        self.connecting.release(holder);
    }

    /// Take one of `destination`'s connection slots for `holder` (a
    /// transfer): true when it may start now - it got a slot, or the
    /// destination multiplexes and needs none - false when it must wait for
    /// one. `destination` is `destinationOf` a request URL; `ask` is the
    /// limit it is held to and its place among the waiters (`SlotAsk`).
    pub fn tryTakeConnectionSlot(self: *NetworkContext, destination: []const u8, holder: *const anyopaque, ask: SlotAsk) Allocator.Error!bool {
        std.Io.Threaded.mutexLockUncancelable(&self.mutex);
        defer std.Io.Threaded.mutexUnlock(&self.mutex);
        return self.slots.tryTake(self.allocator, destination, holder, ask);
    }

    /// How many transfers wait for a connection slot, across every
    /// destination (a Browser-level test's signal).
    pub fn waitingForConnectionSlot(self: *NetworkContext) usize {
        std.Io.Threaded.mutexLockUncancelable(&self.mutex);
        defer std.Io.Threaded.mutexUnlock(&self.mutex);
        return self.slots.waitingCount();
    }

    /// Give back the slot `holder` took, if it took one.
    pub fn releaseConnectionSlot(self: *NetworkContext, holder: *const anyopaque) void {
        std.Io.Threaded.mutexLockUncancelable(&self.mutex);
        defer std.Io.Threaded.mutexUnlock(&self.mutex);
        self.slots.release(self.allocator, holder);
    }

    /// Whether `holder` holds one of its destination's slots: taken, or
    /// handed to it by a release (before the transfer that waited has
    /// started on it).
    pub fn holdsConnectionSlot(self: *NetworkContext, holder: *const anyopaque) bool {
        std.Io.Threaded.mutexLockUncancelable(&self.mutex);
        defer std.Io.Threaded.mutexUnlock(&self.mutex);
        return self.slots.holds(holder);
    }

    /// `destination` answered over HTTP/2: its requests share one
    /// connection from now on and take no slots.
    pub fn noteMultiplexed(self: *NetworkContext, destination: []const u8) Allocator.Error!void {
        std.Io.Threaded.mutexLockUncancelable(&self.mutex);
        defer std.Io.Threaded.mutexUnlock(&self.mutex);
        return self.slots.noteMultiplexed(self.allocator, destination);
    }

    /// Whether `destination` is known to speak HTTP/2 (`noteMultiplexed`): a
    /// transfer to it waits for a connection that can carry it as one more
    /// stream rather than open one of its own (NetworkThread.attend), as
    /// Chromium holds a request to a server it believes supports HTTP/2 for
    /// the session being made (HttpStreamFactory::Job::
    /// ShouldThrottleConnectForSpdy).
    pub fn multiplexes(self: *NetworkContext, destination: []const u8) bool {
        std.Io.Threaded.mutexLockUncancelable(&self.mutex);
        defer std.Io.Threaded.mutexUnlock(&self.mutex);
        const group = self.slots.groups.get(destination) orelse return false;
        return group.multiplexed;
    }
};

/// Fetch 2.6: "Each connection is identified by an associated key (a network
/// partition key), origin (an origin), and credentials (a boolean)." The
/// origin is the request URL's; this is the rest.
pub const ConnectionKey = struct {
    /// The request's network partition key (Fetch 2.7), serialized: its
    /// client's top-level site (InternalRequest.network_partition_key, as
    /// the HTTP cache partition takes it). Null: the request has no client.
    /// BORROWED.
    ///
    /// Its second key is null ([ruling net11-1]), which Fetch 2.7 step 5
    /// allows ("null or an implementation-defined value"). The engines
    /// differ: Chromium's NetworkAnonymizationKey adds an is_cross_site bit
    /// (net/base/network_anonymization_key.h), so a cross-site iframe's
    /// requests to its own host do not share its top-level page's
    /// connections to that host; Gecko's partition key for network state is
    /// the top-level site alone, and Safari's connections follow it too -
    /// measured 2026-12-18 (wpt-results/lanes/net11/probes/611), Firefox 161
    /// and Safari 27.3 sent such an iframe's navigation and fetch on the
    /// page's own connection, Chrome 159 on a new one. Null is chosen on its
    /// merits, not by the count: both ends of that shared connection already
    /// sit under one top-level site, so it links nothing across sites; the
    /// HTTP cache and the connections keep one key; and a page's frames
    /// open fewer connections.
    partition: ?[]const u8 = null,
    /// HTTP-network-or-cache fetch's includeCredentials.
    credentials: bool = false,
};

/// One key's connections (Fetch 2.6's connection pool, the part of it whose
/// key and credentials are one `ConnectionKey`): a curl share holding them,
/// with the DNS lookups and TLS sessions made for them (kit/curl share.zig),
/// and how many transfers have joined it. A NetworkContext's
/// (`NetworkContext.pools`), under its `mutex`.
///
/// It lives while a transfer holds it, and after its last one let go until
/// nothing in it could be reused - `pool_idle_ns` - or until more than
/// `max_idle_pools` pools are idle and it has been idle the longest.
pub const Pool = struct {
    /// Its name in `NetworkContext.pools` (`writePoolKey`). OWNED.
    key: []u8,
    share: *Share,
    /// The transfers that joined its share and that curl has not cleaned
    /// up: curl's own count of the share's handles (a share with one is
    /// never cleaned up: curl_share_cleanup refuses, CURLSHE_IN_USE).
    users: usize = 0,
    /// When its last user let go (the platform's monotonic clock, ns),
    /// while `users` is 0.
    idle_since_ns: u64 = 0,
    /// Pools on their way out of the map, to be destroyed outside its lock.
    next: ?*Pool = null,

    /// The curl share handle a transfer joins (CURLOPT_SHARE).
    pub fn curlShare(self: *Pool) *anyopaque {
        return self.share.curlShare();
    }

    fn destroy(self: *Pool, allocator: Allocator) void {
        // Closes the connections it kept, an HTTP/2 one with a GOAWAY.
        self.share.destroy();
        allocator.free(self.key);
        allocator.destroy(self);
    }
};

/// How long a pool with no transfer is kept: curl's own age past which an
/// idle connection is not reused but closed (CURLOPT_MAXAGE_CONN, 118 s by
/// default: lib/url.c Curl_init_userdefined), rounded up - so letting a pool
/// go then loses no connection curl would have reused.
pub const pool_idle_ns: u64 = 120 * std.time.ns_per_s;

/// How many pools with no transfer a context keeps at most; past it the one
/// idle the longest goes, closing its connections. Each pool keeps its own
/// connections, so a Browser that visits many top-level sites would
/// otherwise keep up to two minutes of them all open - WebKit bounds its
/// sessions isolated by first party the same way, least recently used first
/// (NetworkSessionCocoa.mm maxNumberOfIsolatedSessions, 10). Sixteen: a
/// page's two credentials classes for each of eight recent top-level sites.
pub const max_idle_pools = 16;

/// The bytes a pool's name takes on the stack before it goes to the heap:
/// a top-level site of an ordinary host fits.
const pool_key_buffer = 512;

/// How long `key`'s pool name is (`writePoolKey`).
fn poolKeyLen(key: ConnectionKey) usize {
    return 2 + if (key.partition) |partition| partition.len else 0;
}

/// `key`'s pool name into `out` (`poolKeyLen` bytes at least): its
/// credentials - "c" credentialed, "a" anonymous - then "|" and its network
/// partition key, empty for none. The partition is a serialized site, which
/// holds no "|" (a forbidden host code point, URL 3.1), so no two keys share
/// a name.
fn writePoolKey(out: []u8, key: ConnectionKey) []const u8 {
    const partition = key.partition orelse "";
    out[0] = if (key.credentials) 'c' else 'a';
    out[1] = '|';
    @memcpy(out[2..][0..partition.len], partition);
    return out[0 .. 2 + partition.len];
}

/// How many HTTP/1.x connections a Browser opens to one destination at once.
/// Every browser has six: Chromium, g_max_sockets_per_group's kNormal entry
/// ("Default to allow up to 6 connections per host",
/// net/socket/client_socket_pool_manager.cc); Firefox,
/// network.http.max-persistent-connections-per-server (6, modules/libpref/
/// init/all.js); Safari, CFNetwork's NSURLSessionConfiguration
/// HTTPMaximumConnectionsPerHost ("The default value is 6 in macOS").
/// HTTP/1.1 itself sets no number any more (RFC 9112 9.4: "A client ought to
/// limit the number of simultaneous open connections"), so golden rule 2
/// decides: the browsers' six. Without it a page with 34 XHRs opened 34
/// connections at once, and WPT's server, under a sweep's several runners,
/// reset connections past its listen queue - xhr/send-redirect.htm failed 35
/// of 150 runs under 6x load (lane flaky4). More transfers than that wait,
/// in order, for one to end; none fails.
///
/// In order means the Browser's order, not a scheduler's: a slot that is
/// given back goes, at that moment, to the destination's NEXT waiter - a
/// top-level navigation's first, then the most urgent, the oldest of its
/// urgency (GH #561) - which holds it from then on (`ConnectionSlots.
/// release`); a transfer started later never finds it free. The browsers do
/// the same - Chromium's TransportClientSocketPool::ReleaseSocket ->
/// OnAvailableSocketSlot -> ProcessPendingRequest binds the freed socket to
/// the group's next unbound request (a queue by priority, then arrival:
/// Group::InsertUnboundRequest), and Gecko's nsHttpConnectionMgr dispatches
/// from its pending queue, kept in priority and then arrival order
/// (PendingTransactionQueue::InsertTransactionSorted), when a connection is
/// reclaimed; Safari's CFNetwork is not readable. A top-level navigation's
/// transfer waits ahead of the others and may take a spare connection past
/// the six (`urgent_spare_connections_per_host`). Without the hand-off a
/// page that keeps six
/// requests going - each one's end starting the next, as
/// common/dispatcher/dispatcher.js's `limiter(6)` over its poll loop does -
/// passed the six slots among its own requests for as long as it kept that
/// up: a freed slot went to whoever asked next, and the script that starts
/// the next request runs before the next pump asks for the waiters. A
/// seventh transfer then never started: html/cross-origin-embedder-policy/
/// credentialless/fetch.https.window.js's two popups (their documents'
/// script, then their polls) waited behind the opener's 24 pollers whenever
/// the server was slow enough to keep six of those in flight, and all twelve
/// subtests timed out waiting for popups that never ran (lane flk1).
///
/// Since lane netthread1 the transfers run on the Browser's network thread
/// (scheduler.zig, NetworkThread), as a browser's run in its network stack: a waiter
/// handed a slot starts at once, whatever its agent is doing - a long task, a
/// synchronous XMLHttpRequest, Atomics.wait - and the transfer that gave the
/// slot back was read to its end there too. Before, each agent drove its own
/// curl multi handle from its event loop, so an agent that stopped turning
/// kept every slot its transfers held and every one its waiters were handed
/// (queue item 64; tests/wpt/crane/net-progress-during-long-task.html).
///
/// Two kinds of connection do not count, as in Chromium:
/// - a WebSocket's: Chromium keeps them in a pool of their own
///   (g_max_sockets_per_group's kWebSocket entry, 255: "WebSocket connections
///   are long-lived, and should be treated differently"), so the gate they
///   pass is RFC 6455's one-CONNECTING-per-host (`ConnectingGate`) alone;
/// - a synchronous XMLHttpRequest's: its transfer (LibcurlBackend.send)
///   blocks its agent's thread until it ends, and with it the event loop
///   that would finish the agent's other transfers and free their slots -
///   waiting for a slot there would wait forever.
pub const max_connections_per_host = 6;

/// Which of its destination's limits a transfer is held to.
pub const SlotClass = enum {
    /// The destination's six (`max_connections_per_host`).
    normal,
    /// A top-level navigation's (NetworkRequest.urgent_start).
    urgent,
};

/// RFC 9218's urgency, 0 the most urgent to 7 the least: a request's
/// internal priority (Fetch "fetch" step 15, load_priority.zig), as it goes
/// on the HTTP/2 wire (NetworkRequest.priority).
pub const Urgency = u3;

/// The urgency of a request with no internal priority - one made outside
/// Fetch: RFC 9218 section 4.1's default ("The default value is 3").
pub const default_urgency: Urgency = 3;

/// What a transfer asks of its destination's slots: the limit it is held
/// to, and its urgency, which places it among the waiters of its class
/// (`ConnectionSlots.release`).
pub const SlotAsk = struct {
    class: SlotClass = .normal,
    urgency: Urgency = default_urgency,

    /// An ordinary transfer with no internal priority.
    pub const normal: SlotAsk = .{};
    /// A top-level navigation's: HIGHEST, u=0 (load_priority.compute).
    pub const urgent: SlotAsk = .{ .class = .urgent, .urgency = 0 };

    /// An ordinary transfer of urgency `u`.
    pub fn at(u: Urgency) SlotAsk {
        return .{ .urgency = u };
    }
};

/// How many connections past the six a destination opens for its urgent
/// transfers: a top-level navigation's (GH #523, [ruling net8-1]).
///
/// With its six held - another tab's images that hang, a page's long polls
/// or event streams - a navigation to the destination waited for one of them
/// to end: forever, for a load that never does. The engines differ:
/// - Chromium holds a navigation to the six like any request. Its socket
///   pool's limit per group (g_max_sockets_per_group's kNormal, 6,
///   net/socket/client_socket_pool_manager.cc;
///   TransportClientSocketPool::RequestSocketInternal stalls there,
///   SOCKET_POOL_STALLED_MAX_SOCKETS_PER_GROUP) is lifted only by
///   LOAD_IGNORE_LIMITS, which content/browser/loader/
///   navigation_url_loader_impl.cc CHECKs a navigation never carries ("Sync
///   loads ... should be the only requests that have the ignore limits flag
///   set"). Its group's queue is by priority (Group::InsertUnboundRequest),
///   so a navigation, HIGHEST, is next in line - and still waits for one of
///   the six to end.
/// - Gecko lets an urgent-start transaction open up to
///   network.http.max-urgent-start-excessive-connections-per-host (3) past
///   network.http.max-persistent-connections-per-server (6)
///   (nsHttpConnectionMgr::AtActiveConnectionLimit), and dispatches the
///   urgent-start queue before the others (ProcessPendingQForEntry).
///   nsDocShell.cpp's IsUrgentStart marks a top-level document load, never
///   a subdocument's; FetchDriver, XMLHttpRequestMainThread and imgLoader
///   mark a load started while handling user input.
/// - WebKit's NetworkLoadScheduler (Source/WebKit/NetworkProcess/
///   NetworkLoadScheduler.cpp) holds a page's loads of Low priority or less
///   per host once two loads are active there (maximumActiveCountForLowPriority)
///   while the page loads (LoadSchedulingMode::Prioritized), leaving the
///   rest of CFNetwork's per-host connections to higher priorities; the main
///   frame's main resource skips it (scheduleMainResourceLoad).
/// Gecko's is the one that lets a navigation through whatever holds the
/// six. WebKit's throttle holds back low-priority loads only, and only while
/// a page loads (a long poll's fetch is High), at the cost of every page's
/// image parallelism; Chromium's lets nothing past. The spares are bounded -
/// nine transfers per destination at most - and only a top-level
/// navigation takes one, so a page's own frames cannot spend them. Fetch
/// sets no number at all ("obtain a connection"), so none of this departs
/// from the spec. Gecko's other urgent starts, loads begun by user input,
/// are GH #560.
///
/// CDP, where Chrome defines the surface: a navigation that takes a spare
/// reports no wait for a connection in its Network domain timing where
/// Chrome's would show it stalled until a socket freed; no field changes.
pub const urgent_spare_connections_per_host = 3;

/// How many times a destination's oldest ordinary waiter may be passed over
/// - a younger, more urgent waiter handed a freed slot before it - before
/// it is handed the next slot itself (GH #561, [rulings net9-1, net9-2]).
///
/// Served by urgency alone (Chromium's socket pool, Gecko's pending queue:
/// `ConnectionSlots.handOnOrdinary`), a waiter waits for as long as a more
/// urgent one is queued at every release, and that can be forever:
/// - Chromium's TransportClientSocketPool group queue has no aging
///   (Group::InsertUnboundRequest; Group::SetPriority only moves a request
///   whose own priority changed). Above the pool, its ResourceScheduler
///   holds requests of priority LOW or less at most max_queuing_time - 30
///   times the HTTP RTT, 15 to 120 s (services/network/resource_scheduler/
///   resource_scheduler_params_manager.cc) - and then only releases them
///   into the pool, which is still strict.
/// - Gecko's PendingTransactionQueue::InsertTransactionSorted has none
///   either (ReschedTransaction, again, follows the transaction's own
///   priority).
/// - WebKit's NetworkLoadScheduler::HostContext throttle serves the loads it
///   holds in arrival order and starts every load above Low at once,
///   leaving the order to CFNetwork, which is not readable; the legacy
///   WebResourceLoadScheduler::servePendingRequests served Highest first
///   with no aging.
/// The browsers rarely meet the case: one page's requests to one host seldom
/// keep six more urgent ones queued. Crane meets it whenever several pages
/// poll one host at once - an agent's tabs, a crawl, a test runner's windows
/// (dispatcher.js's limiter(6) per page). A model of the six slots
/// (wpt-results/lanes/net9/evidence/model/slot_model.py, 200 seeds): two
/// pages with 24 receive() loops each and 100 ms polls starve a same-host
/// image for the whole 60 s in 200 of 200 runs under strict priority, none
/// in arrival order (median 100 ms) or with this bound (median 200 ms); two
/// pages of 6 loops: strict's median wait 3.0 s, p90 10.5 s, the bound's
/// 200 ms. One page alone never starves it: its limiter's replacement poll
/// asks after the release that freed the slot. Measured on the two-page
/// shape (crane/net9-image-while-two-pages-poll.html, five runs each): the
/// image TIMEOUT 5 of 5 with this bound compiled out, OK 5 of 5 with it and
/// in arrival order; in Chrome 160 its request never ended in 100 s while
/// about 2,900 polls did (3 of 3).
///
/// So a count, never a clock (a timeout at the symptom is not a design:
/// docs/lessons/architecture-a-freed-slot-given-to-whoever-asks-next-
/// starves-its-waiters.md): the Linux deadline I/O scheduler bounds the
/// reads it prefers over a waiting write the same way (block/mq-deadline.c,
/// writes_starved). Six, one more turn of the destination's six
/// connections: a critical request waits at most one extra hand-off in
/// seven for an old low-priority one, and every waiter is served within
/// (waiters ahead of it when it queued + 1) x 7 hand-offs, whatever arrives
/// after it. Fetch's "obtain a connection" sets no order, so this departs
/// from no spec; it is an order none of the three browsers keeps.
pub const max_waiter_passes = 6;

/// The destination a connection is for - "scheme://host:port", the port
/// explicit - from a request URL (with no userinfo: buildNetworkRequest
/// strips it): Fetch 2.6's connection origin. `buffer` holds the result; a
/// URL whose destination does not fit gives null, and is not limited.
pub fn destinationOf(buffer: *[max_host_key]u8, url: []const u8) ?[]const u8 {
    const scheme_end = std.mem.indexOf(u8, url, "://") orelse return null;
    const scheme = url[0..scheme_end];
    const rest = url[scheme_end + 3 ..];
    const authority_end = std.mem.indexOfAny(u8, rest, "/?#") orelse rest.len;
    const authority = rest[0..authority_end];
    if (authority.len == 0) return null;
    // A port after the host ("]" ends an IPv6 literal, whose colons are not
    // ports).
    const host_end = if (std.mem.lastIndexOfScalar(u8, authority, ':')) |colon|
        (if (std.mem.lastIndexOfScalar(u8, authority, ']')) |bracket| (if (colon > bracket) colon else authority.len) else colon)
    else
        authority.len;
    const host = authority[0..host_end];
    const port: []const u8 = if (host_end < authority.len) authority[host_end + 1 ..] else if (std.ascii.eqlIgnoreCase(scheme, "https")) "443" else if (std.ascii.eqlIgnoreCase(scheme, "http")) "80" else return null;
    return std.fmt.bufPrint(buffer, "{s}://{s}:{s}", .{ scheme, host, port }) catch null;
}

/// The longest connection group key a transfer keeps (`connectionGroupOf`).
pub const max_group_key = 2 * max_host_key + 8;

/// The group of HTTP/1.1 connection slots a transfer to `url` under `key`
/// counts in (`ConnectionSlots`): its pool's name (`writePoolKey`: its
/// credentials and network partition key), "|", and its destination
/// (`destinationOf`) - all three of what identifies a connection (Fetch
/// 2.6), as Chromium's ClientSocketPool::GroupId keys a socket group by
/// destination, privacy mode and NetworkAnonymizationKey. So the six
/// connections a destination gets (`max_connections_per_host`), its three
/// urgent spares, its waiters and whether it speaks HTTP/2 are each key's
/// own: measured 2026-12-18 (wpt-results/lanes/net11/probes/611), Chrome
/// 159, Firefox 161 and Safari 27.3 each sent a request at once while six
/// credentialed requests to its host, or six of another top-level site's,
/// were held, and held one of the same key (Gecko: nsHttpConnectionMgr::
/// AtActiveConnectionLimit counts the connection entry of the request's
/// hash key; WebKit: each credentials class's NSURLSession has its own
/// connection cache). `buffer` holds the result; a key or destination that
/// does not fit gives null, and is not limited.
pub fn connectionGroupOf(buffer: *[max_group_key]u8, url: []const u8, key: ConnectionKey) ?[]const u8 {
    var destination_buf: [max_host_key]u8 = undefined;
    const destination = destinationOf(&destination_buf, url) orelse return null;
    const name_len = poolKeyLen(key);
    if (name_len + 1 + destination.len > buffer.len) return null;
    _ = writePoolKey(buffer, key);
    buffer[name_len] = '|';
    @memcpy(buffer[name_len + 1 ..][0..destination.len], destination);
    return buffer[0 .. name_len + 1 + destination.len];
}

/// The connection slots of a Browser's destinations (`max_connections_per_
/// host` each) and the destinations that multiplex. NOT locked: the
/// context's mutex guards it.
///
/// Chromium's design (net/socket/transport_client_socket_pool.cc, BSD-3;
/// reproduced, not copied): the pool keeps a Group per GroupId in a map
/// (group_map_), each with its own queue of the requests waiting for a socket
/// (Group's unbound requests), and a released socket goes to its own group's
/// next request (ReleaseSocket -> OnAvailableSocketSlot ->
/// ProcessPendingRequest). So here: a group per destination under one
/// connection key (`connectionGroupOf`), found by its key, holding its used
/// slots, its waiters - an urgent class's queue
/// served before the ordinary ones (`SlotClass`), and the ordinary waiters
/// in a queue per urgency, each in arrival order (`handOnOrdinary`: Chromium's
/// RequestQueue, net/base/priority_queue.h, is a list per priority) - and
/// whether it multiplexes, and a map from each holder to its group and its
/// place. No operation walks another destination's transfers, or the
/// waiters ahead of one: asking costs two lookups, and a release hands its
/// slot to the front of one of its group's queues, looking at no more than
/// each queue's front. Before, every ask scanned the whole waiting list and
/// NetworkScheduler.pump asks for every waiter, so a pump cost the square of
/// the waiters (lane tpc, 2026-11-22: a burst of 1600 fetches to one host
/// took 711 ms, of 400 45 ms).
pub const ConnectionSlots = struct {
    /// Each destination's group, by its key (the group OWNS the key).
    groups: std.StringHashMapUnmanaged(*Group) = .empty,
    /// What each holder has: a slot of its group (`ticket` 0), or a place in
    /// one of its group's queues (that place's ticket).
    members: std.AutoHashMapUnmanaged(*const anyopaque, Member) = .empty,
    /// The next place given in a queue (never 0).
    next_ticket: u64 = 1,
    /// Both maps' keys come and go - a holder per transfer, a group per busy
    /// destination - for the Browser's whole life (infra.tombstones).
    groups_guard: TombstoneGuard = .{},
    members_guard: TombstoneGuard = .{},
    /// Unit tests only: how many entries the operations looked at (each
    /// map lookup, each queue entry inspected) - the scaling test's measure.
    probes: usize = 0,

    const Group = struct {
        /// OWNED.
        key: []u8,
        /// How many of its slots are held: `max_connections_per_host` at
        /// most for an ordinary transfer to find in use and still take one,
        /// `urgent_spare_connections_per_host` more for an urgent one.
        used: usize = 0,
        /// Its urgent waiters (`SlotClass.urgent`), served first.
        urgent: Queue = .{},
        /// Its ordinary waiters, a queue per urgency, the most urgent (0)
        /// first.
        ordinary: [levels]Queue = @splat(.{}),
        /// It answered over HTTP/2: its requests take no slots.
        multiplexed: bool = false,
        /// The oldest ordinary waiter whose passes are counted (its ticket;
        /// 0: none yet), and how many younger waiters were handed a slot
        /// before it since it became the oldest (`max_waiter_passes`).
        passed_ticket: u64 = 0,
        passes: u32 = 0,

        const levels = std.math.maxInt(Urgency) + 1;

        fn queue(self: *Group, class: SlotClass, urgency: Urgency) *Queue {
            return switch (class) {
                .urgent => &self.urgent,
                .normal => &self.ordinary[urgency],
            };
        }

        /// How many of its transfers wait, of either class.
        fn waiting(self: *const Group) usize {
            var n: usize = self.urgent.waiting;
            for (self.ordinary) |q| n += q.waiting;
            return n;
        }

        /// Each of its queues.
        fn queues(self: *Group) [levels + 1]*Queue {
            var all: [levels + 1]*Queue = undefined;
            all[0] = &self.urgent;
            for (&self.ordinary, 1..) |*q, i| all[i] = q;
            return all;
        }
    };

    /// The urgent waiters, or the ordinary waiters of one urgency, oldest
    /// first from `head`. A waiter that let go (a cancelled transfer) stays
    /// in the queue until it reaches the front and is passed over: its
    /// entry's ticket is no longer its holder's.
    const Queue = struct {
        entries: std.ArrayListUnmanaged(Waiter) = .empty,
        head: usize = 0,
        /// How many of the entries still wait.
        waiting: usize = 0,
    };

    const Waiter = struct {
        holder: *const anyopaque,
        ticket: u64,
    };

    const Member = struct {
        group: *Group,
        /// 0: holds a slot of `group`; else: its place in `group`'s queue
        /// of its `ask`.
        ticket: u64,
        ask: SlotAsk,
    };

    inline fn probe(self: *ConnectionSlots) void {
        if (builtin.is_test) self.probes += 1;
    }

    /// How many of a destination's slots may be in use for a transfer of
    /// `class` to take one.
    fn limit(class: SlotClass) usize {
        return switch (class) {
            .normal => max_connections_per_host,
            .urgent => max_connections_per_host + urgent_spare_connections_per_host,
        };
    }

    /// A slot of `destination` for `holder` if it holds one - taken before,
    /// or handed to it by a `release` since it last asked - or one is free
    /// for it, or none is needed. A holder that is refused waits, in the
    /// order it first asked among the waiters of its `ask` - its class, and
    /// in the ordinary class its urgency - until a `release` hands it a slot
    /// or it lets go (`release`); asking again meanwhile changes nothing, its
    /// `ask` included. A slot is free for a
    /// newcomer only when its destination has fewer than its class's limit
    /// in use and no waiter is owed one before it: an urgent waiter is owed
    /// any slot, an ordinary one any within the six (`release`). A waiter is
    /// never owed one before a release hands it one, so a waiter that asks
    /// again only hears whether it holds one.
    pub fn tryTake(self: *ConnectionSlots, allocator: Allocator, destination: []const u8, holder: *const anyopaque, ask: SlotAsk) Allocator.Error!bool {
        self.probe();
        if (self.members.get(holder)) |member| {
            if (member.ticket == 0) return true;
            // Its destination multiplexes since it began to wait (a waiter
            // `noteMultiplexed` let go is no member): it waits for nothing.
            if (member.group.multiplexed) {
                self.leaveQueue(allocator, holder, member);
                return true;
            }
            return false;
        }
        self.probe();
        const group = try self.groupOf(allocator, destination);
        if (group.multiplexed) return true;
        const owed = switch (ask.class) {
            .urgent => group.urgent.waiting,
            .normal => group.waiting(),
        };
        if (group.used < limit(ask.class) and owed == 0) {
            self.members_guard.beforeInsert(&self.members);
            try self.members.put(allocator, holder, .{ .group = group, .ticket = 0, .ask = ask });
            group.used += 1;
            return true;
        }
        const ticket = self.next_ticket;
        const q = group.queue(ask.class, ask.urgency);
        try q.entries.append(allocator, .{ .holder = holder, .ticket = ticket });
        errdefer _ = q.entries.pop();
        self.members_guard.beforeInsert(&self.members);
        try self.members.put(allocator, holder, .{ .group = group, .ticket = ticket, .ask = ask });
        self.next_ticket += 1;
        q.waiting += 1;
        return false;
    }

    /// Give back `holder`'s slot, if it has one, and `holder`'s place among
    /// the waiters, if it has one (a transfer cancelled while it waited).
    ///
    /// A slot given back goes, at once, to the destination's oldest urgent
    /// waiter, which may hold any of the destination's slots - Gecko's
    /// ProcessPendingQForEntry dispatches the urgent-start queue first, and
    /// Chromium's ProcessPendingRequest hands a freed socket to the group's
    /// next request by priority, a navigation's HIGHEST - else, when the
    /// slot is one of the six, to its most urgent ordinary waiter, the
    /// oldest of its urgency (`handOnOrdinary`). One freed past the
    /// six goes to nobody: an ordinary transfer starts only while fewer than
    /// six are in flight, as Gecko's AtActiveConnectionLimit holds a
    /// transaction that is not urgent while the host's active connections,
    /// urgent ones counted, number six. A waiter handed a slot holds it from
    /// this moment, and hears so when it next asks.
    pub fn release(self: *ConnectionSlots, allocator: Allocator, holder: *const anyopaque) void {
        self.probe();
        const member = self.members.get(holder) orelse return;
        if (member.ticket != 0) return self.leaveQueue(allocator, holder, member);
        self.forget(holder);
        const group = member.group;
        if (self.handOn(group, &group.urgent)) return;
        if (group.used <= max_connections_per_host and self.handOnOrdinary(group)) return;
        group.used -= 1;
        self.dropIfIdle(allocator, group);
    }

    /// The most urgent of `group`'s ordinary waiters, the oldest of its
    /// urgency, holds the slot a release gave back. Whether one did.
    ///
    /// The order is the one Chromium's and Gecko's pools keep: by priority,
    /// then arrival. Chromium's group queue (TransportClientSocketPool::
    /// Group::InsertUnboundRequest) is a PriorityQueue - a FIFO list per
    /// priority, net/base/priority_queue.h - whose FirstMax a freed socket
    /// goes to (ProcessPendingRequest); Gecko inserts each pending
    /// transaction after those of its priority and before the less urgent
    /// (PendingTransactionQueue::InsertTransactionSorted). WebKit's pool,
    /// CFNetwork, is not readable; WebKit sets each task's priority on it
    /// (NetworkDataTaskCocoa, toNSURLSessionTaskPriority), and its own
    /// throttle (NetworkLoadScheduler::HostContext::schedule) holds loads of
    /// Low priority or less while two loads of the host are active, the
    /// held ones in arrival order; its legacy WebResourceLoadScheduler kept
    /// a queue per priority per host, served Highest first. The structure is
    /// Chromium's (BSD-3; reproduced, not copied): a queue per urgency, so
    /// that a waiter's place costs nothing to find - Gecko's insertion walks
    /// the queue from its back, the square of a burst's waiters (lane tpc's
    /// 1600 fetches). So a render-blocking stylesheet (u=0) or a script
    /// (u=1) no longer waits behind every image (u=3) its page queued
    /// before it for the same destination (GH #561).
    ///
    /// But for the bound none of them keeps (`max_waiter_passes`): once the
    /// destination's oldest ordinary waiter has been passed over six times,
    /// the slot is its. Only an ordinary hand-off to a younger waiter is a
    /// pass - an urgent start's is not (its own class, #523), nor one to an
    /// older waiter - and a waiter that becomes the oldest counts only its
    /// own passes, so the bound never hands one a slot early.
    fn handOnOrdinary(self: *ConnectionSlots, group: *Group) bool {
        // Each urgency's oldest waiter: the most urgent one's, and the
        // oldest of all of them, the destination's oldest ordinary waiter.
        var most_urgent: ?*Queue = null;
        var oldest: ?*Queue = null;
        var oldest_ticket: u64 = 0;
        for (&group.ordinary) |*q| {
            const front = self.liveFront(group, q) orelse continue;
            if (most_urgent == null) most_urgent = q;
            if (oldest == null or front.ticket < oldest_ticket) {
                oldest = q;
                oldest_ticket = front.ticket;
            }
        }
        const next = most_urgent orelse return false;
        if (group.passed_ticket != oldest_ticket) {
            group.passed_ticket = oldest_ticket;
            group.passes = 0;
        }
        const q = if (group.passes >= max_waiter_passes) oldest.? else next;
        if (q != oldest.?) group.passes += 1;
        self.serveFront(q);
        return true;
    }

    /// The oldest of `q`'s waiters, if one waits, holds the slot a release
    /// gave back (Chromium's ProcessPendingRequest: the group's next request
    /// gets the socket). Whether one did.
    fn handOn(self: *ConnectionSlots, group: *Group, q: *Queue) bool {
        _ = self.liveFront(group, q) orelse return false;
        self.serveFront(q);
        return true;
    }

    /// `q`'s oldest waiter that still waits - the waiters ahead of it that
    /// let go are dropped from its front - or null when none waits.
    fn liveFront(self: *ConnectionSlots, group: *const Group, q: *Queue) ?Waiter {
        if (q.waiting == 0) {
            // Only waiters that let go are left in it, if any.
            q.entries.clearRetainingCapacity();
            q.head = 0;
            return null;
        }
        while (q.head < q.entries.items.len) : (q.head += 1) {
            self.probe();
            const waiter = q.entries.items[q.head];
            const member = self.members.get(waiter.holder) orelse continue;
            // Let go since it queued, or its holder queued again later.
            if (member.group != group or member.ticket != waiter.ticket) continue;
            trimQueue(q);
            return q.entries.items[q.head];
        }
        // `waiting` counts a waiter in it.
        invariant.fail(@src(), "a queue counts a waiter it does not hold");
    }

    /// `q`'s front (`liveFront`) holds the slot from now on.
    fn serveFront(self: *ConnectionSlots, q: *Queue) void {
        const waiter = q.entries.items[q.head];
        q.head += 1;
        q.waiting -= 1;
        self.members.getPtr(waiter.holder).?.ticket = 0;
        trimQueue(q);
    }

    /// Whether `holder` holds a slot now.
    pub fn holds(self: *const ConnectionSlots, holder: *const anyopaque) bool {
        const member = self.members.get(holder) orelse return false;
        return member.ticket == 0;
    }

    /// How many transfers wait for a slot, across every destination.
    pub fn waitingCount(self: *const ConnectionSlots) usize {
        var n: usize = 0;
        var it = self.groups.valueIterator();
        while (it.next()) |group| n += group.*.waiting();
        return n;
    }

    /// How many slots are held, across every destination.
    pub fn takenCount(self: *const ConnectionSlots) usize {
        var n: usize = 0;
        var it = self.groups.valueIterator();
        while (it.next()) |group| n += group.*.used;
        return n;
    }

    pub fn noteMultiplexed(self: *ConnectionSlots, allocator: Allocator, destination: []const u8) Allocator.Error!void {
        const group = try self.groupOf(allocator, destination);
        if (group.multiplexed) return;
        group.multiplexed = true;
        // Its waiters wait for nothing now: each starts when it next asks.
        for (group.queues()) |q| {
            for (q.entries.items[q.head..]) |waiter| {
                self.probe();
                const member = self.members.get(waiter.holder) orelse continue;
                if (member.group == group and member.ticket == waiter.ticket) self.forget(waiter.holder);
            }
            q.entries.clearRetainingCapacity();
            q.head = 0;
            q.waiting = 0;
        }
    }

    pub fn deinit(self: *ConnectionSlots, allocator: Allocator) void {
        var it = self.groups.valueIterator();
        while (it.next()) |group| destroyGroup(allocator, group.*);
        self.groups.deinit(allocator);
        self.members.deinit(allocator);
        self.* = .{};
    }

    /// `holder`, which waits in one of `member.group`'s queues, waits no
    /// more. Its entry stays, passed over when it reaches the front.
    fn leaveQueue(self: *ConnectionSlots, allocator: Allocator, holder: *const anyopaque, member: Member) void {
        self.forget(holder);
        const q = member.group.queue(member.ask.class, member.ask.urgency);
        q.waiting -= 1;
        if (q.waiting == 0) {
            q.entries.clearRetainingCapacity();
            q.head = 0;
        }
        self.dropIfIdle(allocator, member.group);
    }

    /// `holder` is no member any more.
    fn forget(self: *ConnectionSlots, holder: *const anyopaque) void {
        if (self.members.remove(holder)) self.members_guard.noteRemoval(&self.members);
    }

    /// `destination`'s group, made the first time it is asked for.
    fn groupOf(self: *ConnectionSlots, allocator: Allocator, destination: []const u8) Allocator.Error!*Group {
        if (self.groups.get(destination)) |group| return group;
        const group = try allocator.create(Group);
        errdefer allocator.destroy(group);
        const key = try allocator.dupe(u8, destination);
        errdefer allocator.free(key);
        group.* = .{ .key = key };
        self.groups_guard.beforeInsert(&self.groups);
        try self.groups.put(allocator, key, group);
        return group;
    }

    /// A group with no slot held, no waiter and no HTTP/2 to remember is
    /// forgotten: a Browser that reaches many hosts keeps only the busy ones.
    fn dropIfIdle(self: *ConnectionSlots, allocator: Allocator, group: *Group) void {
        if (group.used != 0 or group.waiting() != 0 or group.multiplexed) return;
        if (self.groups.remove(group.key)) self.groups_guard.noteRemoval(&self.groups);
        destroyGroup(allocator, group);
    }

    fn destroyGroup(allocator: Allocator, group: *Group) void {
        for (group.queues()) |q| q.entries.deinit(allocator);
        allocator.free(group.key);
        allocator.destroy(group);
    }

    /// The queue's passed-over front given back: all of it when nothing is
    /// left, else the front half once it is most of the queue (amortized:
    /// each entry is moved at most once per halving).
    fn trimQueue(q: *Queue) void {
        const items = q.entries.items;
        if (q.head == items.len) {
            q.entries.clearRetainingCapacity();
            q.head = 0;
        } else if (q.head >= 64 and q.head * 2 >= items.len) {
            const rest = items.len - q.head;
            std.mem.copyForwards(Waiter, items[0..rest], items[q.head..]);
            q.entries.shrinkRetainingCapacity(rest);
            q.head = 0;
        }
    }
};

/// The longest host-and-port key the gate keeps.
pub const max_host_key = 300;

/// RFC 6455 § 4.1 step 2, which WebSockets § 2.1 keeps: "If the client already
/// has a WebSocket connection to the remote host ... identified by /host/ and
/// port /port/ pair ..., the client MUST wait until that connection has been
/// established or for that connection to have failed. There MUST be no more
/// than one connection in a CONNECTING state."
///
/// One holder per key: the connection whose handshake is in flight. Every
/// other connection to that host and port waits, handshake unstarted, until
/// the holder releases - websockets/constructor/014.html times two sockets to a
/// server that stalls each handshake for two seconds. When the handshake
/// blocked the whole event loop the rule held by accident. NOT locked: the
/// context's mutex guards it.
pub const ConnectingGate = struct {
    entries: std.ArrayListUnmanaged(Entry) = .empty,

    const Entry = struct {
        key: [max_host_key]u8,
        len: usize,
        holder: *const anyopaque,
    };

    /// Take `key` for `holder`, or report that someone else holds it.
    pub fn tryAcquire(self: *ConnectingGate, allocator: Allocator, key: []const u8, holder: *const anyopaque) Allocator.Error!bool {
        for (self.entries.items) |e| {
            if (std.mem.eql(u8, e.key[0..e.len], key)) return e.holder == holder;
        }
        var entry: Entry = .{ .key = undefined, .len = @min(key.len, max_host_key), .holder = holder };
        @memcpy(entry.key[0..entry.len], key[0..entry.len]);
        try self.entries.append(allocator, entry);
        return true;
    }

    /// Let go of whatever `holder` holds.
    pub fn release(self: *ConnectingGate, holder: *const anyopaque) void {
        var i: usize = 0;
        while (i < self.entries.items.len) {
            if (self.entries.items[i].holder == holder) {
                _ = self.entries.swapRemove(i);
            } else i += 1;
        }
    }

    pub fn deinit(self: *ConnectingGate, allocator: Allocator) void {
        self.entries.deinit(allocator);
        self.* = .{};
    }
};

test "six connection slots per destination; the seventh waits for a release" {
    var context = NetworkContext.init(std.testing.allocator);
    defer context.deinit();
    var holders: [8]u8 = undefined;
    for (0..max_connections_per_host) |i| try std.testing.expect(try context.tryTakeConnectionSlot("http://a.test:80", &holders[i], .normal));
    try std.testing.expect(!try context.tryTakeConnectionSlot("http://a.test:80", &holders[6], .normal));
    // A holder asking again keeps its slot; another destination has its own.
    try std.testing.expect(try context.tryTakeConnectionSlot("http://a.test:80", &holders[0], .normal));
    try std.testing.expect(try context.tryTakeConnectionSlot("https://a.test:443", &holders[7], .normal));
    context.releaseConnectionSlot(&holders[2]);
    try std.testing.expect(try context.tryTakeConnectionSlot("http://a.test:80", &holders[6], .normal));
    try std.testing.expect(!try context.tryTakeConnectionSlot("http://a.test:80", &holders[2], .normal));
    // Releasing what holds no slot changes nothing.
    var stranger: u8 = 0;
    context.releaseConnectionSlot(&stranger);
    try std.testing.expect(!try context.tryTakeConnectionSlot("http://a.test:80", &holders[2], .normal));
}

test "a freed connection slot goes to the destination's oldest waiter, not to a newcomer" {
    var context = NetworkContext.init(std.testing.allocator);
    defer context.deinit();
    var holders: [10]u8 = undefined;
    const a = "http://a.test:80";
    for (0..max_connections_per_host) |i| try std.testing.expect(try context.tryTakeConnectionSlot(a, &holders[i], .normal));
    // The seventh waits.
    try std.testing.expect(!try context.tryTakeConnectionSlot(a, &holders[6], .normal));
    context.releaseConnectionSlot(&holders[0]);
    // A newcomer does not take the slot the waiter is owed...
    try std.testing.expect(!try context.tryTakeConnectionSlot(a, &holders[7], .normal));
    // ...and another destination's waiters are not this one's.
    try std.testing.expect(try context.tryTakeConnectionSlot("http://b.test:80", &holders[9], .normal));
    // The waiter takes it; the newcomer, now the oldest waiter, the next.
    try std.testing.expect(try context.tryTakeConnectionSlot(a, &holders[6], .normal));
    try std.testing.expect(!try context.tryTakeConnectionSlot(a, &holders[7], .normal));
    context.releaseConnectionSlot(&holders[1]);
    try std.testing.expect(!try context.tryTakeConnectionSlot(a, &holders[8], .normal));
    try std.testing.expect(try context.tryTakeConnectionSlot(a, &holders[7], .normal));
}

test "a release hands its slot to the oldest waiter at once: the waiter holds it before it asks again" {
    var context = NetworkContext.init(std.testing.allocator);
    defer context.deinit();
    var holders: [10]u8 = undefined;
    const a = "http://a.test:80";
    for (0..max_connections_per_host) |i| try std.testing.expect(try context.tryTakeConnectionSlot(a, &holders[i], .normal));
    // Two waiters, oldest first, and one of another destination.
    try std.testing.expect(!try context.tryTakeConnectionSlot(a, &holders[6], .normal));
    try std.testing.expect(!try context.tryTakeConnectionSlot(a, &holders[7], .normal));
    try std.testing.expect(!context.slots.holds(&holders[6]));
    // The release itself makes the oldest waiter the slot's holder (Chromium:
    // ReleaseSocket -> OnAvailableSocketSlot -> ProcessPendingRequest) -
    // nobody has asked again.
    context.releaseConnectionSlot(&holders[0]);
    try std.testing.expect(context.slots.holds(&holders[6]));
    try std.testing.expect(!context.slots.holds(&holders[7]));
    try std.testing.expectEqual(@as(usize, 1), context.slots.waitingCount());
    try std.testing.expectEqual(@as(usize, max_connections_per_host), context.slots.takenCount());
    // The next release hands on to the next waiter, though the first has
    // still not asked.
    context.releaseConnectionSlot(&holders[1]);
    try std.testing.expect(context.slots.holds(&holders[7]));
    try std.testing.expectEqual(@as(usize, 0), context.slots.waitingCount());
    // Each hears of it when it asks, in whichever order.
    try std.testing.expect(try context.tryTakeConnectionSlot(a, &holders[7], .normal));
    try std.testing.expect(try context.tryTakeConnectionSlot(a, &holders[6], .normal));
    // With nobody waiting, a release frees the slot.
    context.releaseConnectionSlot(&holders[2]);
    try std.testing.expectEqual(@as(usize, max_connections_per_host - 1), context.slots.takenCount());
    try std.testing.expect(try context.tryTakeConnectionSlot(a, &holders[8], .normal));
}

test "a cancelled waiter is handed nothing; a waiter cancelled after it was handed a slot gives it to the next" {
    var context = NetworkContext.init(std.testing.allocator);
    defer context.deinit();
    var holders: [10]u8 = undefined;
    const a = "http://a.test:80";
    for (0..max_connections_per_host) |i| try std.testing.expect(try context.tryTakeConnectionSlot(a, &holders[i], .normal));
    // A waiter cancelled while it waits (its transfer releases whatever it
    // has of the gate) is not handed the next slot: the one behind it is.
    try std.testing.expect(!try context.tryTakeConnectionSlot(a, &holders[6], .normal));
    try std.testing.expect(!try context.tryTakeConnectionSlot(a, &holders[7], .normal));
    context.releaseConnectionSlot(&holders[6]);
    context.releaseConnectionSlot(&holders[0]);
    try std.testing.expect(!context.slots.holds(&holders[6]));
    try std.testing.expect(context.slots.holds(&holders[7]));
    // A waiter that was handed a slot and is cancelled before it ever
    // started gives the slot back as any holder does: to the next waiter,
    // at once.
    try std.testing.expect(!try context.tryTakeConnectionSlot(a, &holders[8], .normal));
    try std.testing.expect(!try context.tryTakeConnectionSlot(a, &holders[9], .normal));
    context.releaseConnectionSlot(&holders[1]);
    try std.testing.expect(context.slots.holds(&holders[8]));
    context.releaseConnectionSlot(&holders[8]);
    try std.testing.expect(!context.slots.holds(&holders[8]));
    try std.testing.expect(context.slots.holds(&holders[9]));
    try std.testing.expectEqual(@as(usize, 0), context.slots.waitingCount());
    // Another destination's waiter is not handed this destination's slot.
    const b = "http://b.test:80";
    var others: [7]u8 = undefined;
    for (0..max_connections_per_host) |i| try std.testing.expect(try context.tryTakeConnectionSlot(b, &others[i], .normal));
    try std.testing.expect(!try context.tryTakeConnectionSlot(b, &others[6], .normal));
    context.releaseConnectionSlot(&holders[2]);
    try std.testing.expect(!context.slots.holds(&others[6]));
    context.releaseConnectionSlot(&others[0]);
    try std.testing.expect(context.slots.holds(&others[6]));
}

test "a slot's bookkeeping costs the same with thousands of transfers waiting: a pump that asks for every waiter is linear, not quadratic (Chromium's per-group queue)" {
    var context = NetworkContext.init(std.testing.allocator);
    defer context.deinit();
    const n = 4000;
    const holders = try std.testing.allocator.alloc(u8, n);
    defer std.testing.allocator.free(holders);
    var others: [8]u8 = undefined;
    const a = "http://a.test:80";
    const b = "http://b.test:80";
    // A page's burst to one destination, a few transfers to another.
    for (0..n) |i| try std.testing.expectEqual(i < max_connections_per_host, try context.tryTakeConnectionSlot(a, &holders[i], .normal));
    for (&others, 0..) |*other, i| try std.testing.expectEqual(i < max_connections_per_host, try context.tryTakeConnectionSlot(b, other, .normal));
    // One pump: every waiting transfer asks again (NetworkScheduler.pump).
    // A constant number of entries looked at per ask, not one per waiter
    // ahead of it.
    context.slots.probes = 0;
    for (max_connections_per_host..n) |i| try std.testing.expect(!try context.tryTakeConnectionSlot(a, &holders[i], .normal));
    try std.testing.expect(context.slots.probes <= 8 * n);
    // Every transfer ends, oldest first: each release hands its slot to the
    // oldest waiter at a constant cost, and each waiter, asking after its
    // hand-off, holds the slot.
    context.slots.probes = 0;
    for (0..n) |i| {
        try std.testing.expect(try context.tryTakeConnectionSlot(a, &holders[i], .normal));
        context.releaseConnectionSlot(&holders[i]);
    }
    try std.testing.expect(context.slots.probes <= 16 * n);
    // The other destination was never handed one of a's slots.
    try std.testing.expect(!context.slots.holds(&others[max_connections_per_host]));
    try std.testing.expect(context.slots.holds(&others[0]));
}

test "a top-level navigation opens one of three spare connections past its destination's six; the destination never has more than nine (GH #523)" {
    var context = NetworkContext.init(std.testing.allocator);
    defer context.deinit();
    const a = "http://a.test:80";
    var images: [7]u8 = undefined;
    var navigations: [4]u8 = undefined;
    // A page's six hanging images hold the six.
    for (0..max_connections_per_host) |i| try std.testing.expect(try context.tryTakeConnectionSlot(a, &images[i], .normal));
    // Another image waits for one of them...
    try std.testing.expect(!try context.tryTakeConnectionSlot(a, &images[6], .normal));
    // ...a navigation does not: three of them start past the six.
    for (0..urgent_spare_connections_per_host) |i| try std.testing.expect(try context.tryTakeConnectionSlot(a, &navigations[i], .urgent));
    try std.testing.expect(try context.tryTakeConnectionSlot(a, &navigations[0], .urgent));
    // Nine: a fourth navigation waits too, and nothing has a tenth.
    try std.testing.expect(!try context.tryTakeConnectionSlot(a, &navigations[3], .urgent));
    try std.testing.expectEqual(@as(usize, max_connections_per_host + urgent_spare_connections_per_host), context.slots.takenCount());
    try std.testing.expectEqual(@as(usize, 2), context.slots.waitingCount());
    // The spares are each destination's own.
    const b = "http://b.test:80";
    var others: [8]u8 = undefined;
    for (0..max_connections_per_host) |i| try std.testing.expect(try context.tryTakeConnectionSlot(b, &others[i], .normal));
    try std.testing.expect(!try context.tryTakeConnectionSlot(b, &others[6], .normal));
    try std.testing.expect(try context.tryTakeConnectionSlot(b, &others[7], .urgent));
}

test "a navigation waiting for a spare is handed the next freed slot before the destination's older waiters; a slot freed past the six goes to no ordinary waiter (GH #523)" {
    var context = NetworkContext.init(std.testing.allocator);
    defer context.deinit();
    const a = "http://a.test:80";
    var images: [7]u8 = undefined;
    var navigations: [4]u8 = undefined;
    for (0..max_connections_per_host) |i| try std.testing.expect(try context.tryTakeConnectionSlot(a, &images[i], .normal));
    for (0..urgent_spare_connections_per_host) |i| try std.testing.expect(try context.tryTakeConnectionSlot(a, &navigations[i], .urgent));
    // An image waits, then a navigation behind it.
    try std.testing.expect(!try context.tryTakeConnectionSlot(a, &images[6], .normal));
    try std.testing.expect(!try context.tryTakeConnectionSlot(a, &navigations[3], .urgent));
    // An image ends: its slot goes to the navigation, the younger waiter
    // (Gecko's ProcessPendingQForEntry dispatches the urgent-start queue
    // first; Chromium's group queue puts a HIGHEST request ahead).
    context.releaseConnectionSlot(&images[0]);
    try std.testing.expect(context.slots.holds(&navigations[3]));
    try std.testing.expect(!context.slots.holds(&images[6]));
    // Navigations end: each frees a slot past the six, which the image may
    // not use - the destination's transfers come down to six first.
    for (0..urgent_spare_connections_per_host) |i| {
        context.releaseConnectionSlot(&navigations[i]);
        try std.testing.expect(!context.slots.holds(&images[6]));
    }
    try std.testing.expectEqual(@as(usize, max_connections_per_host), context.slots.takenCount());
    // A slot within the six: the image's.
    context.releaseConnectionSlot(&navigations[3]);
    try std.testing.expect(context.slots.holds(&images[6]));
    try std.testing.expect(try context.tryTakeConnectionSlot(a, &images[6], .normal));
    try std.testing.expectEqual(@as(usize, max_connections_per_host), context.slots.takenCount());
    try std.testing.expectEqual(@as(usize, 0), context.slots.waitingCount());
    // An ordinary newcomer never takes a spare, though three are free.
    var late: u8 = 0;
    try std.testing.expect(!try context.tryTakeConnectionSlot(a, &late, .normal));
}

test "a cancelled navigation waiter is handed nothing; a destination that multiplexes lets its waiting navigations go (GH #523)" {
    var context = NetworkContext.init(std.testing.allocator);
    defer context.deinit();
    const a = "https://a.test:443";
    var images: [7]u8 = undefined;
    var navigations: [6]u8 = undefined;
    for (0..max_connections_per_host) |i| try std.testing.expect(try context.tryTakeConnectionSlot(a, &images[i], .normal));
    for (0..urgent_spare_connections_per_host) |i| try std.testing.expect(try context.tryTakeConnectionSlot(a, &navigations[i], .urgent));
    try std.testing.expect(!try context.tryTakeConnectionSlot(a, &navigations[3], .urgent));
    try std.testing.expect(!try context.tryTakeConnectionSlot(a, &navigations[4], .urgent));
    // The first waiting navigation is cancelled: the freed slot goes to the
    // one behind it.
    context.releaseConnectionSlot(&navigations[3]);
    context.releaseConnectionSlot(&images[0]);
    try std.testing.expect(!context.slots.holds(&navigations[3]));
    try std.testing.expect(context.slots.holds(&navigations[4]));
    // The destination answers over HTTP/2: its waiters, of either class,
    // wait for nothing.
    try std.testing.expect(!try context.tryTakeConnectionSlot(a, &navigations[5], .urgent));
    try std.testing.expect(!try context.tryTakeConnectionSlot(a, &images[6], .normal));
    try context.noteMultiplexed(a);
    try std.testing.expectEqual(@as(usize, 0), context.slots.waitingCount());
    try std.testing.expect(try context.tryTakeConnectionSlot(a, &navigations[5], .urgent));
    try std.testing.expect(try context.tryTakeConnectionSlot(a, &images[6], .normal));
}

test "a more urgent waiter is handed the next freed slot before less urgent ones that queued first; equal urgencies keep their arrival order (GH #561)" {
    var context = NetworkContext.init(std.testing.allocator);
    defer context.deinit();
    const a = "http://a.test:80";
    // A page's first six images hold the six (an image is LOWEST, u=3:
    // load_priority.compute).
    var held: [max_connections_per_host]u8 = undefined;
    for (&held) |*h| try std.testing.expect(try context.tryTakeConnectionSlot(a, h, .at(3)));
    // Two more images wait, then a script (MEDIUM, u=1), a stylesheet
    // (HIGHEST, u=0), another script and a third image.
    var images: [3]u8 = undefined;
    var scripts: [2]u8 = undefined;
    var stylesheet: u8 = 0;
    try std.testing.expect(!try context.tryTakeConnectionSlot(a, &images[0], .at(3)));
    try std.testing.expect(!try context.tryTakeConnectionSlot(a, &images[1], .at(3)));
    try std.testing.expect(!try context.tryTakeConnectionSlot(a, &scripts[0], .at(1)));
    try std.testing.expect(!try context.tryTakeConnectionSlot(a, &stylesheet, .at(0)));
    try std.testing.expect(!try context.tryTakeConnectionSlot(a, &scripts[1], .at(1)));
    try std.testing.expect(!try context.tryTakeConnectionSlot(a, &images[2], .at(3)));
    // Each release hands its slot, at once, to the most urgent waiter, the
    // oldest of its urgency (Chromium: Group::InsertUnboundRequest's queue
    // by priority, then arrival; Gecko: InsertTransactionSorted).
    const order = [_]*const u8{ &stylesheet, &scripts[0], &scripts[1], &images[0], &images[1], &images[2] };
    for (order, 0..) |next, i| {
        context.releaseConnectionSlot(&held[i]);
        try std.testing.expect(context.slots.holds(next));
        for (order[i + 1 ..]) |later| try std.testing.expect(!context.slots.holds(later));
    }
    try std.testing.expectEqual(@as(usize, 0), context.slots.waitingCount());
    try std.testing.expectEqual(@as(usize, max_connections_per_host), context.slots.takenCount());
    // Each hears of it when it asks.
    for (order) |holder| try std.testing.expect(try context.tryTakeConnectionSlot(a, holder, .normal));
}

test "a top-level navigation still goes first: one waiting for a spare is handed the next freed slot before a more urgent ordinary waiter that queued first (GH #523, GH #561)" {
    var context = NetworkContext.init(std.testing.allocator);
    defer context.deinit();
    const a = "http://a.test:80";
    var images: [max_connections_per_host]u8 = undefined;
    var navigations: [urgent_spare_connections_per_host + 1]u8 = undefined;
    var stylesheet: u8 = 0;
    for (&images) |*image| try std.testing.expect(try context.tryTakeConnectionSlot(a, image, .at(3)));
    for (navigations[0..urgent_spare_connections_per_host]) |*navigation| try std.testing.expect(try context.tryTakeConnectionSlot(a, navigation, .urgent));
    // A stylesheet, HIGHEST, waits; then a navigation.
    try std.testing.expect(!try context.tryTakeConnectionSlot(a, &stylesheet, .at(0)));
    try std.testing.expect(!try context.tryTakeConnectionSlot(a, &navigations[urgent_spare_connections_per_host], .urgent));
    // An image ends: the navigation's (Gecko's ProcessPendingQForEntry
    // dispatches the urgent-start queue first).
    context.releaseConnectionSlot(&images[0]);
    try std.testing.expect(context.slots.holds(&navigations[urgent_spare_connections_per_host]));
    try std.testing.expect(!context.slots.holds(&stylesheet));
    // Slots freed past the six go to no ordinary waiter, however urgent.
    for (navigations[0..urgent_spare_connections_per_host]) |*navigation| {
        context.releaseConnectionSlot(navigation);
        try std.testing.expect(!context.slots.holds(&stylesheet));
    }
    // Within the six: the stylesheet's.
    context.releaseConnectionSlot(&navigations[urgent_spare_connections_per_host]);
    try std.testing.expect(context.slots.holds(&stylesheet));
    try std.testing.expectEqual(@as(usize, max_connections_per_host), context.slots.takenCount());
}

test "a cancelled waiter - the head of its urgency, the only one of it, the last - is handed nothing; one cancelled after it was handed a slot gives it to the next by urgency (GH #561)" {
    var context = NetworkContext.init(std.testing.allocator);
    defer context.deinit();
    const a = "http://a.test:80";
    var held: [max_connections_per_host]u8 = undefined;
    for (&held) |*h| try std.testing.expect(try context.tryTakeConnectionSlot(a, h, .at(3)));
    var images: [3]u8 = undefined;
    var stylesheets: [2]u8 = undefined;
    var script: u8 = 0;
    try std.testing.expect(!try context.tryTakeConnectionSlot(a, &images[0], .at(3)));
    try std.testing.expect(!try context.tryTakeConnectionSlot(a, &stylesheets[0], .at(0)));
    try std.testing.expect(!try context.tryTakeConnectionSlot(a, &stylesheets[1], .at(0)));
    try std.testing.expect(!try context.tryTakeConnectionSlot(a, &script, .at(1)));
    try std.testing.expect(!try context.tryTakeConnectionSlot(a, &images[1], .at(3)));
    // The head of the most urgent waiters is cancelled: the one behind it,
    // of the same urgency, is next.
    context.releaseConnectionSlot(&stylesheets[0]);
    context.releaseConnectionSlot(&held[0]);
    try std.testing.expect(!context.slots.holds(&stylesheets[0]));
    try std.testing.expect(context.slots.holds(&stylesheets[1]));
    // The only waiter of its urgency is cancelled: the oldest of the next.
    context.releaseConnectionSlot(&script);
    context.releaseConnectionSlot(&held[1]);
    try std.testing.expect(!context.slots.holds(&script));
    try std.testing.expect(context.slots.holds(&images[0]));
    try std.testing.expect(!context.slots.holds(&images[1]));
    // The last waiter is cancelled: the next release frees its slot.
    context.releaseConnectionSlot(&images[1]);
    try std.testing.expectEqual(@as(usize, 0), context.slots.waitingCount());
    context.releaseConnectionSlot(&held[2]);
    try std.testing.expectEqual(@as(usize, max_connections_per_host - 1), context.slots.takenCount());
    // A waiter handed a slot and cancelled before it started gives the slot
    // to the next waiter by urgency, at once.
    try std.testing.expect(try context.tryTakeConnectionSlot(a, &images[2], .at(3)));
    var late_image: u8 = 0;
    var late_script: u8 = 0;
    try std.testing.expect(!try context.tryTakeConnectionSlot(a, &late_image, .at(3)));
    try std.testing.expect(!try context.tryTakeConnectionSlot(a, &late_script, .at(1)));
    context.releaseConnectionSlot(&held[3]);
    try std.testing.expect(context.slots.holds(&late_script));
    context.releaseConnectionSlot(&late_script);
    try std.testing.expect(context.slots.holds(&late_image));
    try std.testing.expectEqual(@as(usize, 0), context.slots.waitingCount());
    try std.testing.expectEqual(@as(usize, max_connections_per_host), context.slots.takenCount());
}

test "the destination's oldest waiter is passed over by younger, more urgent waiters at most six times, then handed the next slot; a pass by an older waiter does not count (GH #561, [ruling net9-1])" {
    var context = NetworkContext.init(std.testing.allocator);
    defer context.deinit();
    const a = "http://a.test:80";
    // dispatcher.js's shape: a page's polls (fetch(), MEDIUM, u=1) keep the
    // six busy and start a new one as each ends, and an image (u=3) waits.
    var polls: [32]u8 = undefined;
    var image: u8 = 0;
    for (polls[0..max_connections_per_host]) |*poll| try std.testing.expect(try context.tryTakeConnectionSlot(a, poll, .at(1)));
    // Two polls queued before the image: served first, in order - the image
    // is not passed over by them.
    try std.testing.expect(!try context.tryTakeConnectionSlot(a, &polls[6], .at(1)));
    try std.testing.expect(!try context.tryTakeConnectionSlot(a, &polls[7], .at(1)));
    try std.testing.expect(!try context.tryTakeConnectionSlot(a, &image, .at(3)));
    context.releaseConnectionSlot(&polls[0]);
    try std.testing.expect(context.slots.holds(&polls[6]));
    context.releaseConnectionSlot(&polls[1]);
    try std.testing.expect(context.slots.holds(&polls[7]));
    // The image is the oldest waiter now. A younger poll is queued before
    // each release, so a more urgent waiter is always there: six of them
    // pass it...
    var next_poll: usize = 8;
    var next_release: usize = 2;
    for (0..max_waiter_passes) |_| {
        try std.testing.expect(!try context.tryTakeConnectionSlot(a, &polls[next_poll], .at(1)));
        context.releaseConnectionSlot(&polls[next_release]);
        try std.testing.expect(context.slots.holds(&polls[next_poll]));
        try std.testing.expect(!context.slots.holds(&image));
        next_poll += 1;
        next_release += 1;
    }
    // ...and the next slot is the image's, though a poll waits.
    try std.testing.expect(!try context.tryTakeConnectionSlot(a, &polls[next_poll], .at(1)));
    context.releaseConnectionSlot(&polls[next_release]);
    next_release += 1;
    try std.testing.expect(context.slots.holds(&image));
    try std.testing.expect(!context.slots.holds(&polls[next_poll]));
    // The waiting poll is the oldest now, and the next release its.
    var second_image: u8 = 0;
    try std.testing.expect(!try context.tryTakeConnectionSlot(a, &second_image, .at(3)));
    context.releaseConnectionSlot(&polls[next_release]);
    next_release += 1;
    try std.testing.expect(context.slots.holds(&polls[next_poll]));
    next_poll += 1;
    // A new oldest counts its own passes, from none: the second image too
    // is passed over six times.
    for (0..max_waiter_passes) |_| {
        try std.testing.expect(!try context.tryTakeConnectionSlot(a, &polls[next_poll], .at(1)));
        context.releaseConnectionSlot(&polls[next_release]);
        try std.testing.expect(context.slots.holds(&polls[next_poll]));
        try std.testing.expect(!context.slots.holds(&second_image));
        next_poll += 1;
        next_release += 1;
    }
    try std.testing.expect(!try context.tryTakeConnectionSlot(a, &polls[next_poll], .at(1)));
    context.releaseConnectionSlot(&polls[next_release]);
    try std.testing.expect(context.slots.holds(&second_image));
    try std.testing.expect(!context.slots.holds(&polls[next_poll]));
    try std.testing.expectEqual(@as(usize, 1), context.slots.waitingCount());
}

test "an oldest waiter that is cancelled leaves no passes to the next: it counts its own; an urgent start's hand-off passes nobody (GH #561, [ruling net9-1])" {
    var context = NetworkContext.init(std.testing.allocator);
    defer context.deinit();
    const a = "http://a.test:80";
    var polls: [32]u8 = undefined;
    var images: [2]u8 = undefined;
    var navigations: [urgent_spare_connections_per_host + 1]u8 = undefined;
    for (polls[0..max_connections_per_host]) |*poll| try std.testing.expect(try context.tryTakeConnectionSlot(a, poll, .at(1)));
    try std.testing.expect(!try context.tryTakeConnectionSlot(a, &images[0], .at(3)));
    try std.testing.expect(!try context.tryTakeConnectionSlot(a, &images[1], .at(3)));
    var next_poll: usize = max_connections_per_host;
    var next_release: usize = 0;
    // The first image is passed over five times.
    for (0..max_waiter_passes - 1) |_| {
        try std.testing.expect(!try context.tryTakeConnectionSlot(a, &polls[next_poll], .at(1)));
        context.releaseConnectionSlot(&polls[next_release]);
        try std.testing.expect(context.slots.holds(&polls[next_poll]));
        next_poll += 1;
        next_release += 1;
    }
    // Three navigations take the spares; a fourth waits and is handed the
    // next slot. A navigation's hand-off is no pass: urgent start is a class
    // of its own, served first (#523).
    for (navigations[0..urgent_spare_connections_per_host]) |*navigation| try std.testing.expect(try context.tryTakeConnectionSlot(a, navigation, .urgent));
    try std.testing.expect(!try context.tryTakeConnectionSlot(a, &navigations[urgent_spare_connections_per_host], .urgent));
    context.releaseConnectionSlot(&polls[next_release]);
    next_release += 1;
    try std.testing.expect(context.slots.holds(&navigations[urgent_spare_connections_per_host]));
    for (navigations[0..urgent_spare_connections_per_host]) |*navigation| {
        context.releaseConnectionSlot(navigation);
        try std.testing.expect(!context.slots.holds(&images[0]));
    }
    // One more poll passes it: the sixth.
    try std.testing.expect(!try context.tryTakeConnectionSlot(a, &polls[next_poll], .at(1)));
    context.releaseConnectionSlot(&polls[next_release]);
    next_release += 1;
    try std.testing.expect(context.slots.holds(&polls[next_poll]));
    try std.testing.expect(!context.slots.holds(&images[0]));
    next_poll += 1;
    // It is cancelled. The second image, the oldest now, was passed over as
    // often, but counts only its own passes, from none: it is never handed
    // a slot by the bound before it was passed over six times itself.
    context.releaseConnectionSlot(&images[0]);
    for (0..max_waiter_passes) |_| {
        try std.testing.expect(!try context.tryTakeConnectionSlot(a, &polls[next_poll], .at(1)));
        context.releaseConnectionSlot(&polls[next_release]);
        try std.testing.expect(context.slots.holds(&polls[next_poll]));
        try std.testing.expect(!context.slots.holds(&images[1]));
        next_poll += 1;
        next_release += 1;
    }
    try std.testing.expect(!try context.tryTakeConnectionSlot(a, &polls[next_poll], .at(1)));
    context.releaseConnectionSlot(&polls[next_release]);
    try std.testing.expect(context.slots.holds(&images[1]));
    try std.testing.expect(!context.slots.holds(&polls[next_poll]));
}

test "a destination that multiplexes takes no connection slots" {
    var context = NetworkContext.init(std.testing.allocator);
    defer context.deinit();
    var holders: [8]u8 = undefined;
    for (0..max_connections_per_host) |i| try std.testing.expect(try context.tryTakeConnectionSlot("https://h2.test:9000", &holders[i], .normal));
    try std.testing.expect(!try context.tryTakeConnectionSlot("https://h2.test:9000", &holders[6], .normal));
    try context.noteMultiplexed("https://h2.test:9000");
    try std.testing.expect(try context.tryTakeConnectionSlot("https://h2.test:9000", &holders[6], .normal));
    try std.testing.expect(try context.tryTakeConnectionSlot("https://h2.test:9000", &holders[7], .normal));
}

test "a request URL's destination is its scheme, host and port" {
    var buffer: [max_host_key]u8 = undefined;
    try std.testing.expectEqualStrings("http://web-platform.test:8000", destinationOf(&buffer, "http://web-platform.test:8000/xhr/resources/redirect.py?code=301").?);
    try std.testing.expectEqualStrings("https://a.test:443", destinationOf(&buffer, "https://a.test/b").?);
    try std.testing.expectEqualStrings("http://a.test:80", destinationOf(&buffer, "http://a.test?q").?);
    try std.testing.expectEqualStrings("http://[::1]:8080", destinationOf(&buffer, "http://[::1]:8080/").?);
    try std.testing.expectEqualStrings("http://[::1]:80", destinationOf(&buffer, "http://[::1]/x").?);
    try std.testing.expectEqual(@as(?[]const u8, null), destinationOf(&buffer, "data:text/plain,x"));
    try std.testing.expectEqual(@as(?[]const u8, null), destinationOf(&buffer, "http:///x"));
}

test "a destination's connection group is its key's: each credentials class and top-level site, and no key, has its own (GH #611)" {
    var a: [max_group_key]u8 = undefined;
    var b: [max_group_key]u8 = undefined;
    const url = "http://h.test:8080/x?y";
    try std.testing.expectEqualStrings("c|http://a.test|http://h.test:8080", connectionGroupOf(&a, url, .{ .partition = "http://a.test", .credentials = true }).?);
    try std.testing.expectEqualStrings("a|http://a.test|http://h.test:8080", connectionGroupOf(&a, url, .{ .partition = "http://a.test" }).?);
    try std.testing.expectEqualStrings("a||http://h.test:8080", connectionGroupOf(&a, url, .{}).?);
    // Two top-level sites' groups for one destination differ.
    try std.testing.expect(!std.mem.eql(u8, connectionGroupOf(&a, url, .{ .partition = "http://a.test" }).?, connectionGroupOf(&b, url, .{ .partition = "http://b.test" }).?));
    // A key past the buffer is no group (not limited), as a destination
    // past it is.
    var long_site_buf: [max_group_key]u8 = @splat('x');
    @memcpy(long_site_buf[0..7], "http://");
    const long_site: []const u8 = &long_site_buf;
    try std.testing.expectEqual(@as(?[]const u8, null), connectionGroupOf(&a, url, .{ .partition = long_site }));
    try std.testing.expectEqual(@as(?[]const u8, null), connectionGroupOf(&a, "data:,x", .{ .partition = "http://a.test" }));
}

test "six connection slots per connection group: another key's transfer to the destination takes its own at once (GH #611)" {
    var slots: ConnectionSlots = .{};
    defer slots.deinit(std.testing.allocator);
    var a: [max_group_key]u8 = undefined;
    var b: [max_group_key]u8 = undefined;
    const url = "http://h.test/";
    const anonymous = connectionGroupOf(&a, url, .{ .partition = "http://a.test" }).?;
    const credentialed = connectionGroupOf(&b, url, .{ .partition = "http://a.test", .credentials = true }).?;
    var holders: [8]u8 = undefined;
    for (holders[0..6]) |*h| try std.testing.expect(try slots.tryTake(std.testing.allocator, anonymous, h, .normal));
    try std.testing.expect(!try slots.tryTake(std.testing.allocator, anonymous, &holders[6], .normal));
    try std.testing.expect(try slots.tryTake(std.testing.allocator, credentialed, &holders[7], .normal));
    for (&holders) |*h| slots.release(std.testing.allocator, h);
    try std.testing.expectEqual(@as(usize, 0), slots.takenCount());
}

test "a connection key's pool: one per key, its transfers share it; another credentials class, top-level site or no key has its own (GH #611)" {
    const curl_backend = @import("curl_backend.zig");
    try curl_backend.globalInit();
    defer curl_backend.globalCleanup();
    var context = NetworkContext.init(std.testing.allocator);
    defer context.deinit();

    const keys = [_]ConnectionKey{
        .{ .partition = "http://a.test", .credentials = true },
        .{ .partition = "http://a.test" },
        .{ .partition = "http://b.test", .credentials = true },
        .{},
    };
    var pools: [keys.len]*Pool = undefined;
    for (keys, &pools) |key, *pool| pool.* = context.acquirePoolAt(key, 0) orelse return error.NoShare;
    for (pools, 0..) |pool, i| for (pools[i + 1 ..]) |other| {
        try std.testing.expect(pool != other);
        try std.testing.expect(pool.share != other.share);
    };
    // The same key again: the same pool, with two users.
    const again = context.acquirePoolAt(keys[0], 0) orelse return error.NoShare;
    try std.testing.expectEqual(pools[0], again);
    try std.testing.expectEqual(@as(usize, 2), again.users);
    context.releasePoolAt(again, 0);
    for (pools) |pool| context.releasePoolAt(pool, 0);
    try std.testing.expectEqual(keys.len, context.connectionPoolCount());
}

test "an idle pool is let go once curl would reuse none of its connections (pool_idle_ns); one in use, or idle less, stays (GH #611)" {
    const curl_backend = @import("curl_backend.zig");
    try curl_backend.globalInit();
    defer curl_backend.globalCleanup();
    var context = NetworkContext.init(std.testing.allocator);
    defer context.deinit();

    const s = std.time.ns_per_s;
    const old = context.acquirePoolAt(.{ .partition = "http://old.test" }, 1 * s) orelse return error.NoShare;
    context.releasePoolAt(old, 2 * s);
    const busy = context.acquirePoolAt(.{ .partition = "http://busy.test" }, 2 * s) orelse return error.NoShare;
    // Idle for less than pool_idle_ns: kept.
    const recent = context.acquirePoolAt(.{ .partition = "http://recent.test" }, 2 * s + pool_idle_ns - s) orelse return error.NoShare;
    context.releasePoolAt(recent, 2 * s + pool_idle_ns - s);
    try std.testing.expectEqual(@as(usize, 3), context.connectionPoolCount());
    // Past it: the idle one goes, the busy and the recent ones stay.
    const later = context.acquirePoolAt(.{ .partition = "http://busy.test" }, 2 * s + pool_idle_ns + s) orelse return error.NoShare;
    try std.testing.expectEqual(busy, later);
    try std.testing.expectEqual(@as(usize, 2), context.connectionPoolCount());
    try std.testing.expectEqual(@as(?*Pool, null), context.pools.get("a|http://old.test"));
    context.releasePoolAt(later, 2 * s + pool_idle_ns + s);
    context.releasePoolAt(busy, 2 * s + pool_idle_ns + s);
}

test "past max_idle_pools idle pools, the one idle the longest is let go; a busy pool is never counted (GH #611)" {
    const curl_backend = @import("curl_backend.zig");
    try curl_backend.globalInit();
    defer curl_backend.globalCleanup();
    var context = NetworkContext.init(std.testing.allocator);
    defer context.deinit();

    var names: [max_idle_pools + 2][32]u8 = undefined;
    const busy = context.acquirePoolAt(.{ .partition = "http://busy.test" }, 0) orelse return error.NoShare;
    for (&names, 0..) |*name, i| {
        const site = try std.fmt.bufPrint(name, "http://s{d}.test", .{i});
        const pool = context.acquirePoolAt(.{ .partition = site }, i) orelse return error.NoShare;
        context.releasePoolAt(pool, i);
    }
    // The busy one and the newest max_idle_pools idle ones.
    try std.testing.expectEqual(@as(usize, max_idle_pools + 1), context.connectionPoolCount());
    try std.testing.expectEqual(@as(?*Pool, null), context.pools.get("a|http://s0.test"));
    try std.testing.expectEqual(@as(?*Pool, null), context.pools.get("a|http://s1.test"));
    try std.testing.expect(context.pools.get("a|http://s2.test") != null);
    try std.testing.expect(context.pools.get("a|http://busy.test") != null);
    context.releasePoolAt(busy, max_idle_pools + 2);
}

test "the CONNECTING gate keeps one holder per host and port" {
    var context = NetworkContext.init(std.testing.allocator);
    defer context.deinit();
    var a: u8 = 0;
    var b: u8 = 0;
    try std.testing.expect(try context.tryAcquireConnecting("example.test:443", &a));
    try std.testing.expect(try context.tryAcquireConnecting("example.test:443", &a));
    try std.testing.expect(!try context.tryAcquireConnecting("example.test:443", &b));
    try std.testing.expect(try context.tryAcquireConnecting("other.test:443", &b));
    context.releaseConnecting(&a);
    try std.testing.expect(try context.tryAcquireConnecting("example.test:443", &b));
}

test "configure copies the trust it is given" {
    var context = NetworkContext.init(std.testing.allocator);
    defer context.deinit();
    var path = "/certs/ca.pem".*;
    try context.configure(.{ .ca_bundle_path = &path });
    path[1] = 'X';
    try std.testing.expectEqualStrings("/certs/ca.pem", context.certOptions().ca_bundle_path.?);
    try std.testing.expect(context.certOptions().verify_peer);
}

test {
    _ = proxy_rules;
}

test "Chrome's proxy rules: the URL's first usable proxy; one that failed is passed over for the retry delay and the next is tried, ending at direct://" {
    var context = NetworkContext.init(std.testing.allocator);
    defer context.deinit();
    var rules = try proxy_rules.Rules.parse(std.testing.allocator, "http=a.test:1,b.test:2,direct://;https=c.test:3", "*.bypass.test");
    defer rules.deinit();
    try context.configure(.{ .proxy = .{ .rules = &rules } });
    try std.testing.expectEqualStrings("http://a.test:1", context.proxyFor("http://x.test/").?.url);
    try std.testing.expectEqualStrings("http://c.test:3", context.proxyFor("https://x.test/").?.url);
    // Bypassed, explicitly and implicitly (loopback): direct.
    try std.testing.expectEqualStrings("", context.proxyFor("http://www.bypass.test/").?.url);
    try std.testing.expectEqualStrings("", context.proxyFor("http://127.0.0.1:8000/").?.url);
    // a fails: b now, and a is passed over by the next request too.
    try std.testing.expectEqualStrings("http://b.test:2", context.proxyFailed("http://x.test/", "http://a.test:1").?);
    try std.testing.expectEqualStrings("http://b.test:2", context.proxyFor("http://y.test/").?.url);
    // b fails: direct:// is next; after it, nothing.
    try std.testing.expectEqualStrings("", context.proxyFailed("http://x.test/", "http://b.test:2").?);
    try std.testing.expect(context.proxyFailed("http://x.test/", "") == null);
    // a and b bad: they go last (DeprioritizeBadProxyChains), direct:// first.
    try std.testing.expectEqualStrings("", context.proxyFor("http://z.test/").?.url);
    // https's one proxy fails: none left.
    try std.testing.expect(context.proxyFailed("https://x.test/", "http://c.test:3") == null);
}

test "a manual proxy per scheme, none for a scheme it names none, the system's by default" {
    var context = NetworkContext.init(std.testing.allocator);
    defer context.deinit();
    try std.testing.expect(context.proxyFor("http://example.test/") == null);
    try context.configure(.{ .proxy = .{ .manual = .{ .http = "http://proxy.test:3128", .no_proxy = "localhost,.internal" } } });
    const http = context.proxyFor("http://example.test/").?;
    try std.testing.expectEqualStrings("http://proxy.test:3128", http.url);
    try std.testing.expectEqualStrings("localhost,.internal", http.no_proxy.?);
    try std.testing.expectEqualStrings("http://proxy.test:3128", context.proxyFor("ws://example.test/").?.url);
    // No https proxy: an https request goes direct.
    try std.testing.expectEqualStrings("", context.proxyFor("https://example.test/").?.url);
    try context.configure(.{ .proxy = .direct });
    try std.testing.expectEqualStrings("", context.proxyFor("http://example.test/").?.url);
}

test "the user agent string and insecure certificates are the Browser's options" {
    var context = NetworkContext.init(std.testing.allocator);
    defer context.deinit();
    try std.testing.expectEqualStrings(user_agent.default_user_agent, context.userAgent());
    try context.configure(.{ .user_agent = "Mozilla/5.0 (Test) Crane/1", .accept_insecure_certs = true });
    try std.testing.expectEqualStrings("Mozilla/5.0 (Test) Crane/1", context.userAgent());
    try std.testing.expectEqualStrings("5.0 (Test) Crane/1", context.appVersion());
    try std.testing.expect(!context.certOptions().verify_peer);
    try std.testing.expect(!context.certOptions().verify_host);
}

/// An observer whose context names it (the tests below compare contexts).
fn testObserver(tag: *u8) @import("observer.zig").Observer {
    return .{ .context = tag };
}

test "fetch observers are one per installing thread: each thread finds its own, a thread with none finds none, and a thread id the OS reuses after its thread cleared starts with the new observer only" {
    // Lane conc1 B5b, [ruling conc1-33] (b): a Profile's Browsers share the
    // context, each Browser's window thread installs its DevTools'.
    var context = NetworkContext.init(std.testing.allocator);
    defer context.deinit();
    var first: u8 = 1;
    var second: u8 = 2;
    var later: u8 = 3;
    try context.setObserverOn(7, testObserver(&first));
    try context.setObserverOn(8, testObserver(&second));
    try std.testing.expectEqual(@as(*anyopaque, &first), context.slotOf(7).?.observer.context);
    try std.testing.expectEqual(@as(*anyopaque, &second), context.slotOf(8).?.observer.context);
    try std.testing.expect(context.slotOf(9) == null);
    // This test's own thread installed none.
    try std.testing.expect(context.observerHere() == null);
    // Thread 7's Browser ends (Browser.deinit clears it); the OS gives its
    // id to a later Browser's thread, which installs its own.
    context.clearObserverOn(7);
    try std.testing.expect(!context.observesThread(7));
    try std.testing.expect(context.observesThread(8));
    try context.setObserverOn(7, testObserver(&later));
    try std.testing.expectEqual(@as(*anyopaque, &later), context.slotOf(7).?.observer.context);
    try std.testing.expectEqual(@as(*anyopaque, &second), context.slotOf(8).?.observer.context);
    // The freed slot was reused: two slots for two threads.
    var slots: usize = 0;
    var it = context.observers.load(.acquire);
    while (it) |slot| : (it = slot.next) slots += 1;
    try std.testing.expectEqual(@as(usize, 2), slots);
}

test "fetch observers on two threads at once: each thread's observerHere is its own" {
    var context = NetworkContext.init(std.testing.allocator);
    defer context.deinit();
    const Side = struct {
        tag: u8 = 0,
        failure: ?anyerror = null,
        fn main(self: *@This(), network: *NetworkContext) void {
            self.run(network) catch |err| {
                self.failure = err;
            };
        }
        fn run(self: *@This(), network: *NetworkContext) !void {
            try network.setObserver(testObserver(&self.tag));
            defer network.clearObserver();
            for (0..1000) |_| {
                const here = network.observerHere() orelse return error.NoObserver;
                if (here.context != @as(*anyopaque, &self.tag)) return error.AnotherThreadsObserver;
            }
        }
    };
    var a: Side = .{ .tag = 1 };
    var b: Side = .{ .tag = 2 };
    const ta = try std.Thread.spawn(.{}, Side.main, .{ &a, &context });
    const tb = try std.Thread.spawn(.{}, Side.main, .{ &b, &context });
    ta.join();
    tb.join();
    if (a.failure) |err| return err;
    if (b.failure) |err| return err;
    try std.testing.expect(context.observerHere() == null);
}

test "Security.setIgnoreCertificateErrors' override: none, every check on, or the configured checks again" {
    var context = NetworkContext.init(std.testing.allocator);
    defer context.deinit();
    try context.configure(.{ .accept_insecure_certs = true });
    try std.testing.expect(!context.certOptions().verify_peer);
    context.overrideCertErrors(.verify);
    try std.testing.expect(context.certOptions().verify_peer and context.certOptions().verify_host);
    context.overrideCertErrors(.ignore);
    try std.testing.expect(!context.certOptions().verify_peer and !context.certOptions().verify_host);
    context.overrideCertErrors(.configured);
    try std.testing.expect(!context.certOptions().verify_peer);
}

test "a shared context: the first Browser configures it, a later one with the same options changes nothing, one with others is refused" {
    var context = NetworkContext.init(std.testing.allocator);
    defer context.deinit();
    var rules = try proxy_rules.Rules.parse(std.testing.allocator, "http=a.test:1", "");
    defer rules.deinit();
    var same_rules = try proxy_rules.Rules.parse(std.testing.allocator, "http=a.test:1", "");
    defer same_rules.deinit();
    var other_rules = try proxy_rules.Rules.parse(std.testing.allocator, "http=b.test:1", "");
    defer other_rules.deinit();
    try context.configureShared(.{ .user_agent = "UA/1", .proxy = .{ .rules = &rules }, .http_cache = .{ .max_bytes = 1024 } });
    const user_agent_bytes = context.userAgent().ptr;
    try context.configureShared(.{ .user_agent = "UA/1", .proxy = .{ .rules = &same_rules }, .http_cache = .{ .max_bytes = 1024 } });
    // Nothing was made again: the string another Browser reads stays.
    try std.testing.expectEqual(user_agent_bytes, context.userAgent().ptr);
    try std.testing.expectError(error.ProfileNetworkDiffers, context.configureShared(.{ .user_agent = "UA/2", .proxy = .{ .rules = &same_rules }, .http_cache = .{ .max_bytes = 1024 } }));
    try std.testing.expectError(error.ProfileNetworkDiffers, context.configureShared(.{ .user_agent = "UA/1", .proxy = .{ .rules = &other_rules }, .http_cache = .{ .max_bytes = 1024 } }));
    try std.testing.expectError(error.ProfileNetworkDiffers, context.configureShared(.{ .user_agent = "UA/1", .proxy = .{ .rules = &same_rules }, .accept_insecure_certs = true, .http_cache = .{ .max_bytes = 1024 } }));
    try std.testing.expectError(error.ProfileNetworkDiffers, context.configureShared(.{ .user_agent = "UA/1", .proxy = .{ .rules = &same_rules } }));
    try std.testing.expectEqualStrings("UA/1", context.userAgent());
    try std.testing.expectEqualStrings("http://a.test:1", context.proxyFor("http://x.test/").?.url);
}
