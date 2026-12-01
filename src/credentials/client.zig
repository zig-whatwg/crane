//! The client's steps that run in a realm: Credential Management Level 1
//! 2.5 (request, store and create a Credential) and WebAuthn Level 3 5.1
//! (PublicKeyCredential's [[Create]], [[DiscoverFromExternalSource]] and
//! [[Store]], isUserVerifyingPlatformAuthenticatorAvailable,
//! getClientCapabilities). The WebAuthn impls delegate here.
//!
//! A CEREMONY is one create() or get() in flight: its promise, its
//! lifetimeTimer, its signal's abort algorithm, and the request it issues to
//! the authenticators of its tab. Its lifetime, on every path (integrator
//! ruling D6, 2026-11-28):
//! - it SETTLES - an authenticator succeeded or answered InvalidStateError,
//!   its lifetimeTimer expired, its signal aborted, or a step threw: its
//!   timer, abort algorithm and waiter go at once, and a task on its realm's
//!   event loop (DOM manipulation task source) settles the promise, which
//!   the task then releases (Credential Management 2.5.4 step 18: "queue a
//!   task ... to reject p" / "to resolve p"). A task its loop drops unrun
//!   releases the promise unsettled;
//! - its environment ENDS first - the document is unloaded or destroyed
//!   (the unloading document cleanup steps, `endEnvironment`, which run while
//!   the realm still lives): it is dropped, its promise released unsettled;
//! - its TAB closes first (the tab's virtual authenticators end): it stops
//!   waiting for new authenticators and keeps waiting for its timer or
//!   signal, until its environment ends.
//! The pending ceremonies are the Browser's (`Ceremonies`, a BrowserScope
//! supplement), on its window thread; a realm's ceremonies are also its
//! settings object's "active credential types" (2.5.1 step 12.3, 2.5.4
//! step 15).
//!
//! The authenticators a ceremony sees are its tab's virtual authenticators
//! while the tab has an environment (virtual.zig). Otherwise it would issue
//! to the platform's authenticator (platform protocol `webauthn`); no
//! platform Crane builds has one (the headless kit answers none), so a
//! ceremony then waits for its lifetimeTimer and rejects with
//! NotAllowedError - the spec's loop with no authenticator available, and
//! Chrome's answer when no authenticator responds.
//! TODO(webauthn): issue to platform.createCredential / getCredential where
//! platform.capabilities.webauthn is supported (no platform has it yet).
//!
//! LIFETIMETIMER (integrator ruling D7, 2026-11-28, golden rule 2's
//! mechanism step): WebKit's min(120000, timeout ?? 120000) ms -
//! Source/WebKit/UIProcess/WebAuthentication/AuthenticatorManager.cpp
//! initTimeOutTimer (maxTimeOutValue 120000, no lower bound). Firefox's
//! dom/webauthn/WebAuthnUtil.cpp WebAuthnTimeout clamps to [15 s, 120 s]
//! (absent: 30 s); Chromium's content/browser/webauth/
//! authenticator_common_impl.cc AdjustTimeout clamps to [10 s, 10 min]
//! (absent: 10 min) except in a virtual environment, where the timeout is
//! exact. Upper bound 120 s: Firefox and WebKit; no lower bound: WebKit,
//! and Chromium whenever a virtual environment is on.

const std = @import("std");
const Allocator = std.mem.Allocator;
const runtime = @import("runtime");
const engine = @import("engine");
const dom = @import("dom");
const html = @import("html");
const interfaces = @import("interfaces");
const dictionaries = @import("dictionaries");
const platform = @import("platform");
const authenticator = @import("authenticator.zig");
const virtual = @import("virtual.zig");
const keys = @import("keys.zig");
const cbor = @import("cbor.zig");
const base64url = @import("base64url.zig");
const rp_id = @import("rp_id.zig");
const client_data = @import("client_data.zig");
const extensions = @import("extensions.zig");
const options_json = @import("options_json.zig");

const Instance = runtime.Instance;
const JSValue = runtime.JSValue;
const log = std.log.scoped(.credentials);

/// The platform's cryptographically strong bytes (platform protocol 6.3).
pub const random: keys.Random = .{ .fill_fn = platformFill };

fn platformFill(context: ?*anyopaque, bytes: []u8) void {
    _ = context;
    platform.fillRandom(bytes);
}

/// The longest lifetimeTimer, and the one a ceremony with no timeout gets.
pub const max_timeout_ms: u32 = 120000;

/// Chromium's NotAllowedError message (content/browser/webauth/
/// authenticator_common_impl.cc kTimeoutMessage... as Blink words it in
/// credentials_container.cc: the message for a request that timed out or
/// was not allowed).
const not_allowed_message = "The operation either timed out or was not allowed. See: https://www.w3.org/TR/webauthn-2/#sctn-privacy-considerations-client.";

// ============================================================================
// The tab's virtual authenticators
// ============================================================================

/// `tab`'s WebAuthn state, made on first use; null for a closed tab.
pub fn tabStateOf(tab: *runtime.TabScope) Allocator.Error!?*virtual.TabState {
    if (tab.get(.virtual_authenticators, virtual.TabState)) |state| return state;
    if (tab.closed) return null;
    const state = try tab.allocator.create(virtual.TabState);
    state.* = virtual.TabState.init(tab.allocator);
    if (!tab.put(.virtual_authenticators, virtual.TabState, state)) return null;
    return state;
}

/// The WebAuthn state of the tab `tab_id` (a top-level traversable's
/// navigable id: a WebDriver window handle) of the Browser whose scope is
/// `scope`; null when it is no open tab of it. The Browser's window thread.
pub fn tabStateOfTab(scope: *runtime.BrowserScope, tab_id: u64) Allocator.Error!?*virtual.TabState {
    const navigables = dom.browser_state.existingNavigablesIn(scope) orelse return null;
    const bc = navigables.byId(tab_id) orelse return null;
    if (bc.is_closed) return null;
    const tab = bc.getTop().tabScope() orelse return null;
    return tabStateOf(tab);
}

/// The tab of `realm`'s WebAuthn state, if it has one.
fn existingTabState(realm: runtime.Context) ?*virtual.TabState {
    const tab = runtime.TabScope.ofRealm(realm) orelse return null;
    return tab.get(.virtual_authenticators, virtual.TabState);
}

/// The environment of `realm`'s tab, when one is enabled.
fn environmentOf(realm: runtime.Context) ?*virtual.Environment {
    const state = existingTabState(realm) orelse return null;
    return state.environment;
}

// ============================================================================
// The Browser's ceremonies
// ============================================================================

/// The Browser's pending ceremonies (a BrowserScope supplement; window
/// thread only).
pub const Ceremonies = struct {
    allocator: Allocator,
    list: std.ArrayListUnmanaged(*Ceremony) = .empty,
    /// What the last parseCreationOptionsFromJSON() or
    /// parseRequestOptionsFromJSON() returned points at, kept until the
    /// next call (the binding converts the dictionary after the call
    /// returns; calls on the Browser's thread never overlap).
    parsed: ?std.heap.ArenaAllocator = null,

    pub fn init(allocator: Allocator) Ceremonies {
        return .{ .allocator = allocator };
    }

    /// The Browser's end. Every realm's end dropped its ceremonies
    /// (`endEnvironment`); one left had no environment end, and only its
    /// memory goes - the engine has ended.
    pub fn deinit(self: *Ceremonies) void {
        for (self.list.items) |c| {
            c.arena.deinit();
            self.allocator.destroy(c);
        }
        self.list.deinit(self.allocator);
        if (self.parsed) |*arena| arena.deinit();
    }

    /// The arena for a parse call's result, emptied of the last one's.
    fn parseArena(self: *Ceremonies) Allocator {
        if (self.parsed) |*arena| {
            _ = arena.reset(.free_all);
        } else {
            self.parsed = std.heap.ArenaAllocator.init(self.allocator);
        }
        return self.parsed.?.allocator();
    }

    /// Credential Management "active credential types" of `realm`'s settings
    /// object contains "public-key" - the one type Crane's ceremonies are
    /// for.
    fn active(self: *const Ceremonies, realm: runtime.Context) bool {
        for (self.list.items) |c| if (c.realm == realm) return true;
        return false;
    }

    fn remove(self: *Ceremonies, ceremony: *Ceremony) void {
        for (self.list.items, 0..) |c, i| {
            if (c == ceremony) {
                _ = self.list.orderedRemove(i);
                return;
            }
        }
    }
};

fn ceremoniesOf(realm: runtime.Context) ?*Ceremonies {
    const scope = realm.browserScope() orelse return null;
    return scope.of(Ceremonies) catch null;
}

/// HTML's unloading document cleanup steps for WebAuthn: the document's
/// environment ends, and with it every ceremony it has in flight - its
/// promise released unsettled (nobody can hear it), its timer, abort
/// algorithm and waiter gone. Installed once by CredentialsContainer's
/// installHooks (dom.unloading_cleanup.installDocumentOnly). Window thread,
/// with the realm still alive.
pub fn endEnvironment(realm: runtime.Context) void {
    const scope = realm.browserScope() orelse return;
    const registry = scope.existing(Ceremonies) orelse return;
    var i: usize = 0;
    while (i < registry.list.items.len) {
        const c = registry.list.items[i];
        if (c.realm != realm) {
            i += 1;
            continue;
        }
        c.drop();
    }
}

// ============================================================================
// What a ceremony settles with
// ============================================================================

const Failure = union(enum) {
    dom: struct { name: []const u8, message: []const u8 },
    type_error: []const u8,
    /// The signal's abort reason, held.
    reason: engine.Owned,

    fn release(self: Failure) void {
        switch (self) {
            .reason => |r| r.release(),
            else => {},
        }
    }
};

fn domFailure(name: []const u8, message: []const u8) Failure {
    return .{ .dom = .{ .name = name, .message = message } };
}

/// What a successful ceremony made: the fields of the PublicKeyCredential
/// and of its response (WebAuthn 5.1.3 step 22 constructCredentialAlg, 5.1.4.1
/// step 20 "indicates success"). Owned by the ceremony's arena until handed
/// to the settle task, which copies nothing out of it after the
/// PublicKeyCredential copied it in.
pub const CredentialRecord = struct {
    kind: enum { attestation, assertion },
    raw_id: []const u8,
    attachment: authenticator.Attachment,
    client_data_json: []const u8,
    // AuthenticatorAttestationResponse
    attestation_object: []const u8 = &.{},
    /// Lexicographically sorted, unique.
    transports: []const []const u8 = &.{},
    public_key: ?[]const u8 = null,
    public_key_algorithm: i32 = 0,
    // AuthenticatorAttestationResponse.getAuthenticatorData /
    // AuthenticatorAssertionResponse.authenticatorData
    authenticator_data: []const u8,
    // AuthenticatorAssertionResponse
    signature: []const u8 = &.{},
    user_handle: ?[]const u8 = null,
    /// [[clientExtensionsResults]].
    extensions: ClientExtensionResults = .{},
};

/// The client extension outputs a ceremony produced (WebAuthn 9.4, 10.1).
pub const ClientExtensionResults = extensions.Results;

// ============================================================================
// The ceremony
// ============================================================================

const Kind = enum { create, get, store };

const ResidentKey = enum { absent, required, preferred, discouraged };
const UserVerification = enum { required, preferred, discouraged };

const CreateRequest = struct {
    client_data_json: []const u8,
    client_data_hash: [32]u8,
    rp_id: []const u8,
    rp_name: []const u8,
    user_id: []const u8,
    user_name: []const u8,
    user_display_name: []const u8,
    algorithms: []const i64,
    attachment: ?authenticator.Attachment,
    resident_key: ResidentKey,
    require_resident_key: bool,
    user_verification: UserVerification,
    attestation: enum { none, indirect, direct, enterprise },
    attestation_formats: []const []const u8,
    exclude: []const authenticator.Descriptor,
    /// The registration extensions' client processing (steps 11-12).
    extensions: extensions.CreateInputs,
};

const GetRequest = struct {
    client_data_json: []const u8,
    client_data_hash: [32]u8,
    rp_id: []const u8,
    allow: []const authenticator.Descriptor,
    user_verification: UserVerification,
    conditional: bool,
    /// 5.1.4.1 step 3's credentialIdFilter.
    credential_id_filter: []const authenticator.Descriptor,
    /// The authentication extensions' client processing (steps 8-9).
    extensions: extensions.GetInputs,
};

pub const Ceremony = struct {
    registry: *Ceremonies,
    /// The ceremony's own memory: its request, its result.
    arena: std.heap.ArenaAllocator,
    realm: runtime.Context,
    kind: Kind,
    capability: engine.PromiseCapability,
    /// The document the settle task is for (HTML 8.1.7.1: a task whose
    /// document is not fully active waits; one that is gone is dropped).
    document: ?*Instance = null,
    document_generation: u64 = 0,
    signal: ?*Instance = null,
    signal_generation: u64 = 0,
    timer: ?runtime.TimerInterface = null,
    timer_id: runtime.TimerId = 0,
    tab: ?*virtual.TabState = null,
    request: union(enum) {
        none,
        create: CreateRequest,
        get: GetRequest,
    } = .none,

    /// A new ceremony of `realm`, listed in `registry` (its type is active
    /// from now on), with a new promise.
    fn create(registry: *Ceremonies, realm: runtime.Context, kind: Kind) !*Ceremony {
        var capability = try engine.createPromise(realm);
        errdefer engine.releasePromiseCapability(&capability);
        const self = try registry.allocator.create(Ceremony);
        errdefer registry.allocator.destroy(self);
        try registry.list.ensureUnusedCapacity(registry.allocator, 1);
        self.* = .{
            .registry = registry,
            .arena = std.heap.ArenaAllocator.init(registry.allocator),
            .realm = realm,
            .kind = kind,
            .capability = capability,
        };
        registry.list.appendAssumeCapacity(self);
        return self;
    }

    fn scratch(self: *Ceremony) Allocator {
        return self.arena.allocator();
    }

    /// Its timer, abort algorithm and waiter go, and it leaves the
    /// registry: its type is no longer active.
    fn detach(self: *Ceremony) void {
        if (self.timer_id != 0) {
            if (self.timer) |t| _ = t.clearTimeout(self.timer_id);
            self.timer_id = 0;
        }
        self.forgetSignal();
        if (self.tab) |tab| tab.removeWaiter(self);
        self.tab = null;
        self.registry.remove(self);
    }

    fn forgetSignal(self: *Ceremony) void {
        const signal = self.signal orelse return;
        self.signal = null;
        if (runtime.SlabAllocator.generationOf(signal) != self.signal_generation) return;
        dom.abort_algorithms.remove(signal, self);
    }

    /// Ended unsettled: its environment ended.
    fn drop(self: *Ceremony) void {
        self.detach();
        engine.releasePromiseCapability(&self.capability);
        self.free();
    }

    fn free(self: *Ceremony) void {
        const allocator = self.registry.allocator;
        self.arena.deinit();
        allocator.destroy(self);
    }

    fn settled(self: *const Ceremony) bool {
        for (self.registry.list.items) |c| if (c == self) return false;
        return true;
    }

    /// Settles with `outcome` from a task (Credential Management 2.5.1 step
    /// 17, 2.5.4 step 18). The ceremony is over: it leaves the registry,
    /// and the task owns its promise and its memory.
    fn settle(self: *Ceremony, outcome: Outcome) void {
        self.detach();
        const loop = self.realm.getOptionalEventLoop();
        const task = self.registry.allocator.create(SettleTask) catch {
            outcome.release();
            engine.releasePromiseCapability(&self.capability);
            self.free();
            return;
        };
        task.* = .{ .ceremony = self, .outcome = outcome };
        if (loop) |l| {
            l.queueTask(.{
                .callback = SettleTask.run,
                .context = task,
                .drop = SettleTask.dropped,
                .document = self.document,
                .document_generation = self.document_generation,
                .source = .dom_manipulation,
            });
        } else SettleTask.run(task);
    }

    fn fail(self: *Ceremony, failure: Failure) void {
        self.settle(.{ .failure = failure });
    }

    // ------------------------------------------------------------------
    // The lifetimeTimer and the signal
    // ------------------------------------------------------------------

    /// "Start lifetimeTimer" (5.1.3 step 21, 5.1.4.1 step 19).
    fn startTimer(self: *Ceremony, ms: u32) void {
        const timer = self.realm.timer orelse return;
        self.timer = timer;
        self.timer_id = timer.setTimeoutOwned(ms, &timerFired, self, &timerDropped);
    }

    /// "If lifetimeTimer expires": every issued request is cancelled
    /// (authenticatorCancel - a virtual authenticator holds nothing for a
    /// request it did not answer), and the loop ends: step 23 / 21, "Throw a
    /// NotAllowedError".
    fn timerFired(data: ?*anyopaque) void {
        const self: *Ceremony = @ptrCast(@alignCast(data orelse return));
        self.timer_id = 0;
        if (self.settled()) return;
        self.fail(domFailure("NotAllowedError", not_allowed_message));
    }

    /// The timer manager ended with the timer armed: the ceremony stays
    /// with its environment, which ends it.
    fn timerDropped(data: ?*anyopaque) void {
        const self: *Ceremony = @ptrCast(@alignCast(data orelse return));
        self.timer_id = 0;
    }

    fn watchSignal(self: *Ceremony, signal: *Instance) void {
        dom.abort_algorithms.add(signal, .{ .ctx = self, .run = signalAborted, .drop = signalDropped }) catch |err| {
            log.debug("abort algorithm not added: {s}", .{@errorName(err)});
            return;
        };
        self.signal = signal;
        self.signal_generation = runtime.SlabAllocator.generationOf(signal);
    }

    /// "If options.signal is present and aborted": every issued request is
    /// cancelled, then "throw the options.signal's abort reason".
    fn signalAborted(ctx: *anyopaque) void {
        const self: *Ceremony = @ptrCast(@alignCast(ctx));
        const signal = self.signal orelse return;
        self.signal = null;
        const value = interfaces.AbortSignal.get_reason(signal) catch {
            self.fail(domFailure("AbortError", "The operation was aborted."));
            return;
        };
        self.fail(.{ .reason = .{ .value = value } });
    }

    fn signalDropped(ctx: *anyopaque) void {
        const self: *Ceremony = @ptrCast(@alignCast(ctx));
        self.signal = null;
    }

    // ------------------------------------------------------------------
    // The tab's authenticators
    // ------------------------------------------------------------------

    fn waiter(self: *Ceremony) virtual.Waiter {
        return .{ .context = self, .became_available = becameAvailable, .tab_ended = tabEnded };
    }

    fn becameAvailable(context: *anyopaque, va: *virtual.VirtualAuthenticator) void {
        const self: *Ceremony = @ptrCast(@alignCast(context));
        if (self.issue(va) == .declined) self.userCancelled();
    }

    fn tabEnded(context: *anyopaque) void {
        const self: *Ceremony = @ptrCast(@alignCast(context));
        self.tab = null;
    }

    /// Issues the request to every authenticator available now, then waits
    /// for one to become available (5.1.3 step 22, 5.1.4.1 step 20: "This
    /// includes the case where an authenticator was available upon
    /// lifetimeTimer initiation").
    fn issueToAvailable(self: *Ceremony) void {
        const tab_scope = runtime.TabScope.ofRealm(self.realm) orelse return;
        const tab = (tabStateOf(tab_scope) catch null) orelse return;
        tab.addWaiter(self.waiter()) catch return;
        self.tab = tab;
        const env = tab.environment orelse return;
        var declined = false;
        var i: usize = 0;
        while (i < env.authenticators.items.len) : (i += 1) {
            switch (self.issue(env.authenticators.items[i])) {
                // Settled: the ceremony is its settle task's from now on.
                .settled => return,
                .waiting => {},
                .declined => declined = true,
            }
        }
        // No authenticator could do it, and the user touched one that
        // could not: the process ends (`userCancelled`). Every available
        // authenticator was asked first, so one that can answer does.
        if (declined) self.userCancelled();
    }

    /// What issuing the request to one authenticator came to.
    const Issued = enum {
        /// It answered, and the ceremony is settled.
        settled,
        /// It was not a candidate, or it waits for the user.
        waiting,
        /// The user touched it and it could not do what was asked: it
        /// does not meet the request's requirements, or it answered with
        /// an error status not equivalent to InvalidStateError.
        declined,
    };

    /// `.declined` for an authenticator the user consents through - the
    /// touch happened - else `.waiting`: an authenticator whose user never
    /// consents (WebDriver isUserConsenting false, CDP
    /// automaticPresenceSimulation false) is never touched.
    fn declinedBy(model: *const authenticator.Authenticator) Issued {
        return if (model.options.is_user_consenting) .declined else .waiting;
    }

    /// The user touched an authenticator that could not do what was asked,
    /// and the process ends: "If the user exercises a user agent
    /// user-interface option to cancel the process ... throw a
    /// NotAllowedError" (5.1.3 step 22, 5.1.4.1 step 20).
    ///
    /// A stated deviation from the spec's loop, which would only drop that
    /// authenticator from issuedRequests and wait for lifetimeTimer (the
    /// integrator's confirmation, 2026-11-28 5:15 AM ET). The browsers end
    /// the request (AGENTS.md golden rule 2, no newer spec involved): Chromium
    /// reports each such touch to its request UI, which ends the request
    /// with NOT_ALLOWED_ERROR, at once for a virtual authenticator
    /// (content/browser/webauth/authenticator_common_impl.cc,
    /// SignalFailureToRequestDelegate for kAuthenticatorMissingResidentKeys,
    /// kAuthenticatorMissingUserVerification, kAuthenticatorMissingLargeBlob,
    /// kUserConsentButCredentialNotRecognized), and Firefox rejects
    /// the same requests. wpt.fyi fb385fbf9c (2026-11-27), files whose
    /// requests nothing could answer, with no short timeout:
    /// createcredential-resident-key Chrome 158 15/15, Firefox 161 14/15;
    /// getcredential-allowcredentials 6/6 and 6/6;
    /// createcredential-large-blob-not-supported Chrome 6/6. Never for an
    /// authenticator whose user does not consent: nothing was touched
    /// (`declinedBy`; tests/devtools/webauthn1_ceremony_test.zig pins both).
    fn userCancelled(self: *Ceremony) void {
        self.fail(domFailure("NotAllowedError", not_allowed_message));
    }

    /// Issues the request to `va`.
    fn issue(self: *Ceremony, va: *virtual.VirtualAuthenticator) Issued {
        return switch (self.request) {
            .create => self.issueCreate(va),
            .get => self.issueGet(va),
            .none => .waiting,
        };
    }

    /// 5.1.3 step 22, "If an authenticator becomes available".
    fn issueCreate(self: *Ceremony, va: *virtual.VirtualAuthenticator) Issued {
        const req = &self.request.create;
        const model = &va.model;
        // 2. authenticatorSelection: an authenticator that cannot meet it is
        // skipped ("continue"). One of the wrong attachment is not offered
        // at all; one the user touches that cannot meet the rest declines
        // (`userCancelled`).
        if (req.attachment) |attachment| if (attachment != model.attachment()) return .waiting;
        switch (req.resident_key) {
            .required => if (!model.canStoreDiscoverable()) return declinedBy(model),
            .preferred, .discouraged => {},
            .absent => if (req.require_resident_key and !model.canStoreDiscoverable()) return declinedBy(model),
        }
        if (req.user_verification == .required and !model.canVerifyUser()) return declinedBy(model);
        // 10.1.5 registration step 2.2: support "required" ignores a
        // candidate that cannot store large blobs.
        if (req.extensions.excludes(model)) return declinedBy(model);
        // 3. The effective resident key requirement.
        const require_resident_key = switch (req.resident_key) {
            .required => true,
            .preferred => model.canStoreDiscoverable(),
            .discouraged => false,
            .absent => req.require_resident_key,
        };
        // 4. The effective user verification requirement.
        const require_user_verification = switch (req.user_verification) {
            .required => true,
            .preferred => model.canVerifyUser(),
            .discouraged => false,
        };
        // 5. enterpriseAttestationPossible: Crane supports no enterprise
        // attestation. 6-7. attestationFormats: ["none"] for "none".
        const formats: []const []const u8 = if (req.attestation == .none) &.{"none"} else req.attestation_formats;
        // 8-9. excludeCredentialDescriptorList: every descriptor (step 9.1's
        // transport skip is a MAY this client does not take).
        // 9.3. authenticatorMakeCredential.
        const result = va.makeCredential(random, .{
            .client_data_hash = req.client_data_hash,
            .rp_id = req.rp_id,
            .rp_name = req.rp_name,
            .user_id = req.user_id,
            .user_name = req.user_name,
            .user_display_name = req.user_display_name,
            .require_resident_key = require_resident_key,
            .require_user_presence = true,
            .require_user_verification = require_user_verification,
            .algorithms = req.algorithms,
            .exclude = req.exclude,
            .enterprise_attestation_possible = false,
            .attestation_formats = formats,
            // 9.3's authenticatorExtensions (9.4).
            .extensions = req.extensions.authenticatorInputs(),
        }) catch {
            // The authenticator failed to answer (out of memory): it leaves
            // issuedRequests, with no touch.
            return .waiting;
        };
        switch (result) {
            // 10. Issued; the authenticator never answers.
            .pending => return .waiting,
            .failed => |status| switch (status) {
                // "If any authenticator returns an error status equivalent
                // to InvalidStateError": cancel the rest, throw it.
                .invalid_state => {
                    self.fail(domFailure("InvalidStateError", "The user attempted to register an authenticator that contains one of the credentials already registered with the relying party."));
                    return .settled;
                },
                // Any other error status: the authenticator leaves
                // issuedRequests, and the user who touched it ends the
                // process (`userCancelled`).
                else => return declinedBy(model),
            },
            .ok => |output| {
                var out = output;
                defer out.deinit(model.allocator);
                const record = self.attestationRecord(va, &out) catch {
                    self.fail(domFailure("NotAllowedError", not_allowed_message));
                    return .settled;
                };
                self.settle(.{ .credential = record });
                return .settled;
            },
        }
    }

    /// "If any authenticator indicates success" for create: the
    /// credentialCreationData, and constructCredentialAlg's steps that need
    /// no global (step 1's attestation conveyance, the transports).
    fn attestationRecord(self: *Ceremony, va: *virtual.VirtualAuthenticator, out: *authenticator.MakeCredentialOutput) !CredentialRecord {
        const req = &self.request.create;
        const a = self.scratch();
        var attestation_object: []const u8 = try a.dupe(u8, out.attestation_object);
        // constructCredentialAlg 1, "none": replace potentially identifying
        // information - unless self attestation (AAGUID zero, "packed", no
        // x5c) is used.
        if (req.attestation == .none) {
            if (!try isSelfAttestation(a, attestation_object)) {
                attestation_object = try noneAttestationObject(a, out.auth_data);
            }
        }
        // 5.2.1.1: the credential public key's SPKI, for getPublicKey().
        var public_key: ?[]const u8 = null;
        var decode_arena = std.heap.ArenaAllocator.init(a);
        const cose = cbor.decode(decode_arena.allocator(), out.public_key) catch null;
        if (cose) |value| public_key = keys.spkiFromCose(a, value) catch null;
        // [[transports]]: the transports the authenticator is believed to
        // support, sorted and unique - the one it was reached over.
        const transports = try a.alloc([]const u8, 1);
        transports[0] = va.model.options.transport.name();
        return .{
            .kind = .attestation,
            .raw_id = try a.dupe(u8, out.credential_id),
            .attachment = va.model.attachment(),
            .client_data_json = req.client_data_json,
            .attestation_object = attestation_object,
            .transports = transports,
            .public_key = public_key,
            .public_key_algorithm = out.algorithm,
            .authenticator_data = try a.dupe(u8, out.auth_data),
            // [[clientExtensionsResults]]: each extension's client output.
            .extensions = try extensions.createResults(a, req.extensions, &va.model, out),
        };
    }

    /// 5.1.4.2 "issuing a credential request to an authenticator", then the
    /// answer's handling (5.1.4.1 step 20).
    fn issueGet(self: *Ceremony, va: *virtual.VirtualAuthenticator) Issued {
        const req = &self.request.get;
        const model = &va.model;
        if (req.conditional) {
            // 5.1.4.1 step 20, an authenticator that supports
            // silentCredentialDiscovery under conditional mediation: its
            // discoverable credentials are offered to the user once they
            // interact with a form control whose autocomplete has
            // "webauthn". Crane shows no such UI, so the user never
            // selects one; the ceremony waits for its signal.
            return .waiting;
        }
        // 1. userVerification required on an authenticator that cannot.
        if (req.user_verification == .required and !model.canVerifyUser()) return declinedBy(model);
        // 2. The effective user verification requirement for assertion.
        const require_user_verification = switch (req.user_verification) {
            .required => true,
            .preferred => model.canVerifyUser(),
            .discouraged => false,
        };
        var saved_credential_id: ?[]const u8 = null;
        var allow: ?[]const authenticator.Descriptor = null;
        if (req.allow.len > 0) {
            // 3.1-3.2. The descriptors bound to this authenticator: matched
            // by rpId, id and type (every descriptor here is "public-key").
            var list: std.ArrayListUnmanaged(authenticator.Descriptor) = .empty;
            for (req.allow) |descriptor| {
                const credential = model.lookup(descriptor.id) orelse continue;
                if (!std.mem.eql(u8, credential.rp_id, req.rp_id)) continue;
                list.append(self.scratch(), descriptor) catch return .waiting;
            }
            // 3.3. None: the authenticator cannot handle the request (the
            // user's touch finds none of the credentials on it).
            if (list.items.len == 0) return declinedBy(model);
            // 3.5. Exactly one: savedCredentialIds[authenticator].
            if (list.items.len == 1) saved_credential_id = list.items[0].id;
            allow = list.items;
        }
        // 3.7 / the empty list: authenticatorGetAssertion.
        const result = va.getAssertion(.{
            .rp_id = req.rp_id,
            .client_data_hash = req.client_data_hash,
            .allow = allow,
            .require_user_presence = true,
            .require_user_verification = require_user_verification,
            .extensions = req.extensions.authenticatorInputs(),
        }) catch return .waiting;
        switch (result) {
            .pending => return .waiting,
            // "If any authenticator returns an error status": it leaves
            // issuedRequests, and the user who touched it ends the process
            // (`userCancelled`).
            .failed => return declinedBy(model),
            .ok => |output| {
                var out = output;
                defer out.deinit(model.allocator);
                const a = self.scratch();
                // assertionCreationData.credentialIdResult.
                const id = a.dupe(u8, saved_credential_id orelse out.credential_id) catch return .waiting;
                // 3. A credentialIdFilter that does not list it.
                if (req.credential_id_filter.len > 0) {
                    var listed = false;
                    for (req.credential_id_filter) |d| if (std.mem.eql(u8, d.id, id)) {
                        listed = true;
                    };
                    if (!listed) return .waiting;
                }
                // 4. "If credentialIdFilter is empty and userHandleResult is
                // null, continue." Stated deviation: only under conditional
                // mediation, the one case step 3 leaves the filter to an
                // RP's allowCredentials. For any other request the filter is
                // always empty (step 4.1), and the step would drop every
                // assertion without a user handle - every U2F authenticator's
                // - which all three browsers return: getcredential-passing,
                // whose authenticator is "ctap1/u2f", passes 15/15 in Chrome
                // 158, Firefox 161 and Safari 27.2 (wpt.fyi fb385fbf9c,
                // 2026-11-27).
                if (req.conditional and req.credential_id_filter.len == 0 and out.user_handle == null) return .waiting;
                // The extensions' outputs: the large blob read or written on
                // the asserted credential (10.1.5 steps 3.2, 4.2), then each
                // client output.
                const large_blob = extensions.largeBlob(model, out.credential, req.extensions.large_blob, a) catch return .waiting;
                const results = extensions.getResults(a, req.extensions, &out, large_blob) catch return .waiting;
                const record: CredentialRecord = .{
                    .kind = .assertion,
                    .raw_id = id,
                    .attachment = model.attachment(),
                    .client_data_json = req.client_data_json,
                    .authenticator_data = a.dupe(u8, out.auth_data) catch return .waiting,
                    .signature = a.dupe(u8, out.signature) catch return .waiting,
                    .user_handle = if (out.user_handle) |h| (a.dupe(u8, h) catch return .waiting) else null,
                    .extensions = results,
                };
                self.settle(.{ .credential = record });
                return .settled;
            },
        }
    }
};

/// constructCredentialAlg step 1.1: "the aaguid in the attested credential
/// data is 16 zero bytes, credentialCreationData.attestationObjectResult.fmt
/// is "packed", and "x5c" is absent".
fn isSelfAttestation(scratch: Allocator, attestation_object: []const u8) !bool {
    const object = cbor.decode(scratch, attestation_object) catch return false;
    const fmt = object.getText("fmt") orelse return false;
    if (fmt != .text or !std.mem.eql(u8, fmt.text, "packed")) return false;
    const statement = object.getText("attStmt") orelse return false;
    if (statement.getText("x5c") != null) return false;
    const auth_data = object.getText("authData") orelse return false;
    if (auth_data != .bytes) return false;
    const parsed = authenticator.parseAuthenticatorData(scratch, auth_data.bytes) catch return false;
    const aaguid = parsed.aaguid orelse return false;
    for (aaguid) |b| if (b != 0) return false;
    return true;
}

/// constructCredentialAlg step 1.2.1: fmt "none" and an empty attStmt (8.7),
/// over the same authenticator data (6.5.4).
fn noneAttestationObject(a: Allocator, auth_data: []const u8) ![]const u8 {
    var out: std.ArrayListUnmanaged(u8) = .empty;
    const w: cbor.Writer = .{ .allocator = a, .out = &out };
    try w.mapHeader(3);
    try w.text("fmt");
    try w.text("none");
    try w.text("attStmt");
    try w.mapHeader(0);
    try w.text("authData");
    try w.bytes(auth_data);
    return out.items;
}

const Outcome = union(enum) {
    failure: Failure,
    credential: CredentialRecord,
    /// "Resolve p with null" (mediation "silent", 2.5.1 step 17.4) or with
    /// undefined (preventSilentAccess, a void promise).
    null_value,
    undefined_value,

    fn release(self: Outcome) void {
        switch (self) {
            .failure => |f| f.release(),
            else => {},
        }
    }
};

/// The task that settles a ceremony's promise. It owns the ceremony (its
/// promise, its memory) from `settle` on.
const SettleTask = struct {
    ceremony: *Ceremony,
    outcome: Outcome,

    fn run(context: ?*anyopaque) void {
        const self: *SettleTask = @ptrCast(@alignCast(context.?));
        // A realm the adapter has retired has nobody to hear it.
        if (self.ceremony.realm.hasEngine()) {
            engine.runTaskInRealm(self.ceremony.realm, steps, self) catch {};
        }
        self.finish();
    }

    fn steps(data: ?*anyopaque) void {
        const self: *SettleTask = @ptrCast(@alignCast(data.?));
        const c = self.ceremony;
        const realm = c.realm;
        switch (self.outcome) {
            .failure => |failure| {
                const reason: engine.Owned = switch (failure) {
                    .dom => |d| engine.createDOMException(realm, d.name, d.message) catch return,
                    .type_error => |message| engine.createSimpleException(realm, .TypeError, message) catch return,
                    .reason => |r| {
                        engine.rejectPromise(&c.capability, r.value) catch {};
                        return;
                    },
                };
                defer reason.release();
                engine.rejectPromise(&c.capability, reason.value) catch {};
            },
            .credential => |*record| {
                // constructCredentialAlg / the get steps' pubKeyCred, made
                // with the realm's global.
                const credential = makePublicKeyCredential(realm, record) catch |err| {
                    log.debug("PublicKeyCredential not made: {s}", .{@errorName(err)});
                    return;
                };
                // The promise's wrapper owns it from here; one never wrapped
                // (the resolve failed) is still this task's, and freed.
                const generation = runtime.SlabAllocator.generationOf(credential);
                defer credential.releaseIfUnwrapped(generation);
                engine.resolvePromise(&c.capability, .{ .instance = credential }) catch |err| {
                    log.debug("PublicKeyCredential not resolved: {s}", .{@errorName(err)});
                };
            },
            .null_value => engine.resolvePromise(&c.capability, JSValue.jsNull) catch {},
            .undefined_value => engine.resolvePromise(&c.capability, JSValue.jsUndefined) catch {},
        }
    }

    /// The loop ends with the task still queued (or its document is gone):
    /// the promise is released unsettled.
    fn dropped(context: ?*anyopaque) void {
        const self: *SettleTask = @ptrCast(@alignCast(context.?));
        self.finish();
    }

    fn finish(self: *SettleTask) void {
        const c = self.ceremony;
        self.outcome.release();
        engine.releasePromiseCapability(&c.capability);
        const allocator = c.registry.allocator;
        c.free();
        allocator.destroy(self);
    }
};

/// The PublicKeyCredential a successful ceremony returns, with its response,
/// associated with `realm`'s global.
fn makePublicKeyCredential(realm: runtime.Context, record: *const CredentialRecord) !*Instance {
    const id_text = try base64url.encode(realm.allocator, record.raw_id);
    defer realm.allocator.free(id_text);
    return interfaces.PublicKeyCredential.initWith(realm.allocator, realm, .{
        .credential = Credential{ .id = id_text, .type = "public-key" },
        .public_key_credential = record,
    });
}

/// Credential Management 2.2's slots a Credential is made with: its id and
/// its interface object's [[type]].
pub const Credential = struct {
    id: []const u8,
    type: []const u8,
};

// ============================================================================
// The settings object
// ============================================================================

/// What a ceremony needs of its settings object.
const Settings = struct {
    realm: runtime.Context,
    global: *Instance,
    document: *Instance,
    /// The serialization of the settings object's origin; "null" when
    /// opaque. Owned by the caller's arena.
    origin: []const u8,
    /// The origin's effective domain, or null for an opaque origin.
    effective_domain: ?[]const u8,
    same_origin_with_ancestors: bool,
    /// The serialization of the top-level origin.
    top_origin: ?[]const u8,
};

/// The current settings object of a call on `instance`, its Window and its
/// associated Document; null for a realm that is not a Window's.
fn currentWindow(instance: *Instance) ?struct { realm: runtime.Context, global: *Instance, document: *Instance } {
    const realm = engine.currentRealm() orelse instance.ctx;
    const global = dom.global_settings.liveGlobalOf(realm) orelse return null;
    if (global.stateAs(interfaces.Window.State) == null) return null;
    const document = interfaces.Window.get_document(global) catch return null;
    return .{ .realm = realm, .global = global, .document = document };
}

fn fullyActive(document: *Instance) bool {
    return dom.document_activity.fullyActive(document, runtime.SlabAllocator.generationOf(document));
}

fn settingsOf(a: Allocator, realm: runtime.Context, global: *Instance, document: *Instance) !Settings {
    const origin = try originOf(a, global);
    return .{
        .realm = realm,
        .global = global,
        .document = document,
        .origin = origin,
        .effective_domain = effectiveDomain(global, origin),
        .same_origin_with_ancestors = try sameOriginWithAncestors(a, global, origin),
        .top_origin = topOriginOf(a, global),
    };
}

fn originOf(a: Allocator, global: *Instance) ![]const u8 {
    const settings = dom.global_settings.of(global) orelse return "null";
    const serialized = settings.origin(global) catch return "null";
    defer global.ctx.allocator.free(serialized);
    return a.dupe(u8, serialized);
}

fn topOriginOf(a: Allocator, global: *Instance) ?[]const u8 {
    const top = (dom.global_settings.topLevelOriginOf(global) catch return null) orelse return null;
    defer global.ctx.allocator.free(top);
    return a.dupe(u8, top) catch null;
}

/// HTML "effective domain" of an origin: null for an opaque one, its domain
/// when document.domain set one, else its host.
fn effectiveDomain(global: *Instance, origin: []const u8) ?[]const u8 {
    if (std.mem.eql(u8, origin, "null")) return null;
    if (dom.global_settings.originRecordOf(global)) |record| {
        if (record.domain) |domain| return domain;
    }
    return hostOfSerializedOrigin(origin);
}

fn hostOfSerializedOrigin(serialized: []const u8) ?[]const u8 {
    const start = (std.mem.indexOf(u8, serialized, "://") orelse return null) + 3;
    const rest = serialized[start..];
    if (rest.len == 0) return null;
    if (rest[0] == '[') return rest[0 .. (std.mem.indexOfScalar(u8, rest, ']') orelse return null) + 1];
    return rest[0 .. std.mem.indexOfScalar(u8, rest, ':') orelse rest.len];
}

/// Credential Management 2.1.1.1 "same-origin with its ancestors".
fn sameOriginWithAncestors(a: Allocator, global: *Instance, origin: []const u8) !bool {
    // 1-3. A Window has a Document; it needs a browsing context.
    var navigable = dom.browser_state.browsingContextOf(global) orelse return false;
    // 4-6. Every ancestor's active document is same origin with `origin`.
    while (navigable.parent) |parent| {
        navigable = parent;
        const document_ptr = navigable.getActiveDocument() orelse return false;
        const document: *Instance = @ptrCast(@alignCast(document_ptr));
        const record = (dom.document_origin.shareable(document) catch return false) orelse return false;
        const serialized = record.serialized orelse return false;
        if (std.mem.eql(u8, serialized, "null") or !std.mem.eql(u8, serialized, origin)) return false;
    }
    _ = a;
    // 7.
    return true;
}

// ============================================================================
// navigator.credentials.create() - Credential Management 2.5.4
// ============================================================================

fn rejected(realm: runtime.Context, failure: Failure) !JSValue {
    switch (failure) {
        .dom => |d| {
            const reason = try engine.createDOMException(realm, d.name, d.message);
            defer reason.release();
            return (try engine.createRejectedPromise(realm, reason.value)).take();
        },
        .type_error => |message| {
            const reason = try engine.createSimpleException(realm, .TypeError, message);
            defer reason.release();
            return (try engine.createRejectedPromise(realm, reason.value)).take();
        },
        .reason => |r| {
            defer r.release();
            return (try engine.createRejectedPromise(realm, r.value)).take();
        },
    }
}

fn abortReason(signal: *Instance) !Failure {
    return .{ .reason = .{ .value = try interfaces.AbortSignal.get_reason(signal) } };
}

/// CredentialsContainer.create(options): "Create a Credential".
pub fn create(container: *Instance, options: dictionaries.CredentialCreationOptions) !JSValue {
    // 1-4. settings, global, document.
    const window = currentWindow(container) orelse {
        // 9.1. "global does not have an associated Document".
        return rejected(engine.currentRealm() orelse container.ctx, domFailure("NotSupportedError", "The global object has no associated Document."));
    };
    const realm = window.realm;
    // 5.
    if (!fullyActive(window.document)) return rejected(realm, domFailure("InvalidStateError", "The document is not fully active."));
    // 6.
    if (options.signal) |signal| {
        if (try interfaces.AbortSignal.get_aborted(signal)) return rejected(realm, try abortReason(signal));
    }
    // 8. options' relevant credential interface objects: one per credential
    // type member present (the Credential Type Registry's Options Member
    // Identifiers).
    var count: usize = 0;
    if (options.publicKey != null) count += 1;
    if (options.password != null) count += 1;
    if (options.federated != null) count += 1;
    if (options.digital != null) count += 1;
    // 9. None, or more than one.
    if (count != 1) return rejected(realm, domFailure("NotSupportedError", "Exactly one credential type must be requested."));
    // PasswordCredential, FederatedCredential and DigitalCredential are not
    // implemented: as a browser without them (their members do not exist
    // there, so the options name no interface - step 9.2).
    const pk_options = options.publicKey orelse return rejected(realm, domFailure("NotSupportedError", "This credential type is not supported."));
    // 10. The Create Permissions Policy: "publickey-credentials-create".
    if (!(dom.policy_containers.allowedToUse(window.document, .publickey_credentials_create) catch false)) {
        return rejected(realm, domFailure("NotAllowedError", "The 'publickey-credentials-create' feature is not enabled in this document."));
    }
    // 12. PublicKeyCredential is not origin bound. 13. Its
    // [[implicitMediation]] is null.
    // 14-15. "public-key" in the active credential types.
    const registry = ceremoniesOf(realm) orelse return rejected(realm, domFailure("NotAllowedError", not_allowed_message));
    if (registry.active(realm)) return rejected(realm, domFailure("NotAllowedError", "A request is already pending."));
    // 16-17. Active; p.
    const ceremony = try Ceremony.create(registry, realm, .create);
    ceremony.document = window.document;
    ceremony.document_generation = runtime.SlabAllocator.generationOf(window.document);
    const promise = engine.retainValue(realm, ceremony.capability.promiseValue().?) catch |err| {
        ceremony.drop();
        return err;
    };
    // 18. In parallel: [[Create]](origin, options, sameOriginWithAncestors).
    // Its synchronous steps run now; what they throw rejects p from a task.
    createSteps(ceremony, window.global, window.document, options, pk_options) catch |err| switch (err) {
        error.OutOfMemory => ceremony.fail(domFailure("NotAllowedError", not_allowed_message)),
    };
    // 20.
    return promise.take();
}

const Error = error{OutOfMemory};

/// WebAuthn 5.1.3 PublicKeyCredential's [[Create]], up to step 22's loop,
/// which the ceremony's events drive.
fn createSteps(c: *Ceremony, global: *Instance, document: *Instance, options: dictionaries.CredentialCreationOptions, pk: dictionaries.PublicKeyCredentialCreationOptions) Error!void {
    const a = c.scratch();
    const realm = c.realm;
    const settings = try settingsOf(a, realm, global, document);
    const mediation = options.mediation orelse ._optional_;
    // 2. A caller that is not same-origin with its ancestors.
    if (!settings.same_origin_with_ancestors) {
        // 2.1.
        if (mediation == ._conditional_) return c.fail(domFailure("NotAllowedError", "Conditional create is not allowed in a cross-origin frame."));
        // 2.2.
        if (!html.user_activation.hasTransientActivation(global)) {
            return c.fail(domFailure("NotAllowedError", "The document does not have transient activation."));
        }
        // 2.3.
        html.user_activation.consume(global);
    }
    // 4. lifetimeTimer.
    const lifetime_ms: u32 = @min(max_timeout_ms, pk.timeout orelse max_timeout_ms);
    // 5. user.id: at most 64 bytes. The spec says "between 1 and 64"; the
    // browsers split, and Crane follows the majority (AGENTS.md golden rule
    // 2, no newer spec involved; the integrator's ruling, 2026-11-28 6:11 AM
    // ET: "accept an empty user.id"): Chrome
    // rejects only a user handle over 64 bytes (Blink's
    // authentication_credentials_container.cc CredentialsContainer::create,
    // "User handle exceeds 64 bytes.") and so does Firefox (Gecko's
    // dom/webauthn/WebAuthnHandler.cpp MakeCredential, "user.id is too
    // long"); WebKit enforces both bounds (AuthenticatorCoordinator.cpp
    // create, step 5). webauthn/createcredential-nested-frame.https.html
    // creates with an empty user.id and expects success: Chrome 158 5/5,
    // Firefox 161 4/5, Safari 27.2 1/5 (wpt.fyi fb385fbf9c, 2026-11-27).
    const user_id = (try copyBytes(a, realm, pk.user.id)) orelse return c.fail(.{ .type_error = "user.id is not a BufferSource." });
    if (user_id.len > 64) return c.fail(.{ .type_error = "User handle exceeds 64 bytes." });
    // 6. An opaque callerOrigin.
    if (std.mem.eql(u8, settings.origin, "null")) return c.fail(domFailure("NotAllowedError", "The origin of the document is opaque."));
    // 7. effectiveDomain must be a valid domain.
    const effective = settings.effective_domain orelse return c.fail(domFailure("SecurityError", "The effective domain of the document is not a valid domain."));
    if (!try rp_id.isValidDomain(a, effective)) return c.fail(domFailure("SecurityError", "The effective domain of the document is not a valid domain."));
    // 8. The RP ID. Crane does not support related origin requests (5.11):
    // an RP ID that is not a registrable domain suffix of, or equal to, the
    // effective domain is a SecurityError.
    var rp: []const u8 = effective;
    if (pk.rp.id) |requested| {
        if (!try rp_id.isRegistrableDomainSuffixOfOrEqualTo(a, requested.asSlice(), effective)) {
            return c.fail(domFailure("SecurityError", "The relying party ID is not a registrable domain suffix of, nor equal to the current domain."));
        }
        rp = try a.dupe(u8, requested.asSlice());
    }
    // 9-10. credTypesAndPubKeyAlgs.
    var algorithms: std.ArrayListUnmanaged(i64) = .empty;
    if (pk.pubKeyCredParams.len == 0) {
        try algorithms.appendSlice(a, &.{ keys.cose_es256, keys.cose_rs256 });
    } else {
        for (pk.pubKeyCredParams) |current| {
            // 10.1. A type this implementation does not support.
            if (!std.mem.eql(u8, current.type.asSlice(), "public-key")) continue;
            try algorithms.append(a, current.alg);
        }
        if (algorithms.items.len == 0) return c.fail(domFailure("NotSupportedError", "None of the requested algorithms are supported."));
    }
    // 11-12. Extensions (WebAuthn 9.4): each supported registration
    // extension's client processing (extensions.zig).
    var create_extensions: extensions.CreateInputs = .{};
    if (pk.extensions) |ext| {
        if (try extensions.readCreate(a, realm, ext, &create_extensions)) |rejection| return c.fail(failureOf(rejection));
    }
    // 13-15. collectedClientData, clientDataJSON, clientDataHash.
    const challenge = (try copyBytes(a, realm, pk.challenge)) orelse return c.fail(.{ .type_error = "challenge is not a BufferSource." });
    const challenge_text = try base64url.encode(a, challenge);
    const client_data_json = try client_data.serialize(a, .{
        .type = "webauthn.create",
        .challenge = challenge_text,
        .origin = settings.origin,
        .cross_origin = !settings.same_origin_with_ancestors,
        .top_origin = if (!settings.same_origin_with_ancestors) settings.top_origin else null,
    });
    // 16. An aborted signal.
    if (options.signal) |signal| {
        if (interfaces.AbortSignal.get_aborted(signal) catch false) {
            return c.fail(abortReason(signal) catch domFailure("AbortError", "The operation was aborted."));
        }
    }
    // 19. Conditional mediation: Crane has mediated no authentication the
    // user could have consented through (it has no password manager).
    if (mediation == ._conditional_) return c.fail(domFailure("NotAllowedError", "Conditional create needs a recently mediated authentication."));
    // The excluded credentials (step 22.9's input), their bytes copied now.
    var exclude: std.ArrayListUnmanaged(authenticator.Descriptor) = .empty;
    if (pk.excludeCredentials) |list| {
        for (list) |descriptor| {
            if (!std.mem.eql(u8, descriptor.type.asSlice(), "public-key")) continue;
            const id = (try copyBytes(a, realm, descriptor.id)) orelse continue;
            try exclude.append(a, .{ .id = id });
        }
    }
    // authenticatorSelection, with unknown values ignored (5.4.4).
    var attachment: ?authenticator.Attachment = null;
    var resident_key: ResidentKey = .absent;
    var require_resident_key = false;
    var user_verification: UserVerification = .preferred;
    if (pk.authenticatorSelection) |selection| {
        if (selection.authenticatorAttachment) |value| {
            if (std.mem.eql(u8, value.asSlice(), "platform")) attachment = .platform;
            if (std.mem.eql(u8, value.asSlice(), "cross-platform")) attachment = .cross_platform;
        }
        if (selection.residentKey) |value| {
            if (std.mem.eql(u8, value.asSlice(), "required")) resident_key = .required;
            if (std.mem.eql(u8, value.asSlice(), "preferred")) resident_key = .preferred;
            if (std.mem.eql(u8, value.asSlice(), "discouraged")) resident_key = .discouraged;
        }
        require_resident_key = selection.requireResidentKey orelse false;
        if (selection.userVerification) |value| user_verification = userVerificationOf(value.asSlice());
    }
    var attestation: @FieldType(CreateRequest, "attestation") = .none;
    if (pk.attestation) |value| {
        const v = value.asSlice();
        // 5.4.7: unknown values are treated as if absent - "none".
        if (std.mem.eql(u8, v, "indirect")) attestation = .indirect;
        if (std.mem.eql(u8, v, "direct")) attestation = .direct;
        if (std.mem.eql(u8, v, "enterprise")) attestation = .enterprise;
    }
    var formats: std.ArrayListUnmanaged([]const u8) = .empty;
    if (pk.attestationFormats) |list| {
        for (list) |f| try formats.append(a, try a.dupe(u8, f.asSlice()));
    }
    c.request = .{ .create = .{
        .client_data_json = client_data_json,
        .client_data_hash = client_data.hash(client_data_json),
        .rp_id = rp,
        .rp_name = try a.dupe(u8, pk.rp.base.name.asSlice()),
        .user_id = user_id,
        .user_name = try a.dupe(u8, pk.user.base.name.asSlice()),
        .user_display_name = try a.dupe(u8, pk.user.displayName.asSlice()),
        .algorithms = algorithms.items,
        .attachment = attachment,
        .resident_key = resident_key,
        .require_resident_key = require_resident_key,
        .user_verification = user_verification,
        .attestation = attestation,
        .attestation_formats = formats.items,
        .exclude = exclude.items,
        .extensions = create_extensions,
    } };
    // 21. Start lifetimeTimer; the signal can now abort the loop.
    if (options.signal) |signal| c.watchSignal(signal);
    c.startTimer(lifetime_ms);
    // 22. The loop: the authenticators available now, and any that
    // becomes available later.
    c.issueToAvailable();
}

fn userVerificationOf(value: []const u8) UserVerification {
    if (std.mem.eql(u8, value, "required")) return .required;
    if (std.mem.eql(u8, value, "discouraged")) return .discouraged;
    // "preferred", and an unknown value treated as absent (5.8.6).
    return .preferred;
}

/// WebIDL "get a copy of the bytes held by the buffer source" ("All
/// BufferSource objects used in this algorithm MUST be snapshotted when the
/// algorithm begins").
const copyBytes = extensions.copyBytes;

/// The ceremony's failure for an extension's processing error.
fn failureOf(rejection: extensions.Rejection) Failure {
    return switch (rejection) {
        .dom => |d| domFailure(d.name, d.message),
        .type_error => |message| .{ .type_error = message },
    };
}

// ============================================================================
// navigator.credentials.get() - Credential Management 2.5.1
// ============================================================================

/// CredentialsContainer.get(options): "Request a Credential".
pub fn get(container: *Instance, options: dictionaries.CredentialRequestOptions) !JSValue {
    const window = currentWindow(container) orelse {
        return rejected(engine.currentRealm() orelse container.ctx, domFailure("NotSupportedError", "The global object has no associated Document."));
    };
    const realm = window.realm;
    // 4.
    if (!fullyActive(window.document)) return rejected(realm, domFailure("InvalidStateError", "The document is not fully active."));
    // 5.
    if (options.signal) |signal| {
        if (try interfaces.AbortSignal.get_aborted(signal)) return rejected(realm, try abortReason(signal));
    }
    // 6-7. The relevant credential interface objects.
    var count: usize = 0;
    if (options.publicKey != null) count += 1;
    if (options.password orelse false) count += 1;
    if (options.federated != null) count += 1;
    if (options.digital != null) count += 1;
    if (options.identity != null) count += 1;
    if (options.otp != null) count += 1;
    if (count == 0) return rejected(realm, domFailure("NotSupportedError", "No supported credential type was requested."));
    // 8. "public-key"'s types allowed in the same get() request are none.
    if (count > 1) return rejected(realm, domFailure("NotSupportedError", "Public key credentials cannot be requested with other credential types."));
    const pk_options = options.publicKey orelse return rejected(realm, domFailure("NotSupportedError", "This credential type is not supported."));
    const mediation = options.mediation orelse ._optional_;
    // 12.1. PublicKeyCredential supports conditional mediation.
    // 12.2. uiMode "immediate": PublicKeyCredential does not support it -
    // WebAuthn (Editor's Draft of 25 August 2026) defines no immediate
    // mediation, so this is a TypeError, as the merged specs say. Its
    // definition is w3c/webauthn PR #2291 ("Add Immediate uiMode", open,
    // L4 milestone); Chrome ships it (148), and Mozilla's and WebKit's
    // standards positions (mozilla/standards-positions#1239,
    // WebKit/standards-positions#504) are open. An open PR is not a newer
    // spec under golden rule 2 (integrator ruling, 2026-11-28 5:15 AM ET);
    // revisit when #2291 merges. webauthn/getcredential-ui-mode-
    // immediate.https.html tests Chrome's behaviour.
    if (options.uiMode) |mode| {
        if (std.mem.eql(u8, mode.asSlice(), "immediate")) return rejected(realm, .{ .type_error = "PublicKeyCredential does not support uiMode 'immediate'." });
    }
    // 12.3.
    const registry = ceremoniesOf(realm) orelse return rejected(realm, domFailure("NotAllowedError", not_allowed_message));
    if (registry.active(realm)) return rejected(realm, domFailure("NotAllowedError", "A request is already pending."));
    // 14. The Get Permissions Policy: "publickey-credentials-get".
    if (!(dom.policy_containers.allowedToUse(window.document, .publickey_credentials_get) catch false)) {
        return rejected(realm, domFailure("NotAllowedError", "The 'publickey-credentials-get' feature is not enabled in this document."));
    }
    // 15-16.
    const ceremony = try Ceremony.create(registry, realm, .get);
    ceremony.document = window.document;
    ceremony.document_generation = runtime.SlabAllocator.generationOf(window.document);
    const promise = engine.retainValue(realm, ceremony.capability.promiseValue().?) catch |err| {
        ceremony.drop();
        return err;
    };
    // 17.1-17.3. [[CollectFromCredentialStore]] is Credential's default for
    // PublicKeyCredential: an empty set.
    // 17.4. "silent": resolve with null.
    if (mediation == ._silent_) {
        ceremony.settle(.null_value);
        return promise.take();
    }
    // 17.5-17.6. The user chooses the one interface object;
    // [[DiscoverFromExternalSource]].
    discoverSteps(ceremony, window.global, window.document, options, pk_options, mediation) catch |err| switch (err) {
        error.OutOfMemory => ceremony.fail(domFailure("NotAllowedError", not_allowed_message)),
    };
    return promise.take();
}

/// WebAuthn 5.1.4.1 [[DiscoverFromExternalSource]], up to step 20's loop.
fn discoverSteps(c: *Ceremony, global: *Instance, document: *Instance, options: dictionaries.CredentialRequestOptions, pk: dictionaries.PublicKeyCredentialRequestOptions, mediation: anytype) Error!void {
    const a = c.scratch();
    const realm = c.realm;
    const settings = try settingsOf(a, realm, global, document);
    const conditional = mediation == ._conditional_;
    // The allowCredentials descriptors of type "public-key", bytes copied.
    var allow: std.ArrayListUnmanaged(authenticator.Descriptor) = .empty;
    if (pk.allowCredentials) |list| {
        for (list) |descriptor| {
            if (!std.mem.eql(u8, descriptor.type.asSlice(), "public-key")) continue;
            const id = (try copyBytes(a, realm, descriptor.id)) orelse continue;
            try allow.append(a, .{ .id = id });
        }
    }
    // 3. Conditional: allowCredentials becomes the credentialIdFilter, and
    // lifetimeTimer is infinite. 4. Otherwise the timeout's.
    const allow_all = allow;
    var credential_id_filter: []const authenticator.Descriptor = &.{};
    var lifetime_ms: ?u32 = null;
    if (conditional) {
        credential_id_filter = allow.items;
        allow = .empty;
    } else {
        lifetime_ms = @min(max_timeout_ms, pk.timeout orelse max_timeout_ms);
    }
    // 5.
    if (std.mem.eql(u8, settings.origin, "null")) return c.fail(domFailure("NotAllowedError", "The origin of the document is opaque."));
    // 6.
    const effective = settings.effective_domain orelse return c.fail(domFailure("SecurityError", "The effective domain of the document is not a valid domain."));
    if (!try rp_id.isValidDomain(a, effective)) return c.fail(domFailure("SecurityError", "The effective domain of the document is not a valid domain."));
    // 7. The RP ID (no related origin requests).
    var rp: []const u8 = effective;
    if (pk.rpId) |requested| {
        if (!try rp_id.isRegistrableDomainSuffixOfOrEqualTo(a, requested.asSlice(), effective)) {
            return c.fail(domFailure("SecurityError", "The relying party ID is not a registrable domain suffix of, nor equal to the current domain."));
        }
        rp = try a.dupe(u8, requested.asSlice());
    }
    // 8-9. Extensions (WebAuthn 9.4): each supported authentication
    // extension's client processing (extensions.zig), against
    // options.allowCredentials' IDs.
    var get_extensions: extensions.GetInputs = .{};
    if (pk.extensions) |ext| {
        const allow_ids = try a.alloc([]const u8, allow_all.items.len);
        for (allow_all.items, allow_ids) |d, *id| id.* = d.id;
        if (try extensions.readGet(a, realm, ext, allow_ids, &get_extensions)) |rejection| return c.fail(failureOf(rejection));
    }
    // 10-12.
    const challenge = (try copyBytes(a, realm, pk.challenge)) orelse return c.fail(.{ .type_error = "challenge is not a BufferSource." });
    const challenge_text = try base64url.encode(a, challenge);
    const client_data_json = try client_data.serialize(a, .{
        .type = "webauthn.get",
        .challenge = challenge_text,
        .origin = settings.origin,
        .cross_origin = !settings.same_origin_with_ancestors,
        .top_origin = if (!settings.same_origin_with_ancestors) settings.top_origin else null,
    });
    // 13.
    if (options.signal) |signal| {
        if (interfaces.AbortSignal.get_aborted(signal) catch false) {
            return c.fail(abortReason(signal) catch domFailure("AbortError", "The operation was aborted."));
        }
    }
    c.request = .{ .get = .{
        .client_data_json = client_data_json,
        .client_data_hash = client_data.hash(client_data_json),
        .rp_id = rp,
        .allow = allow.items,
        .user_verification = if (pk.userVerification) |v| userVerificationOf(v.asSlice()) else .preferred,
        .conditional = conditional,
        .credential_id_filter = credential_id_filter,
        .extensions = get_extensions,
    } };
    // 19. Start lifetimeTimer (none: infinity).
    if (options.signal) |signal| c.watchSignal(signal);
    if (lifetime_ms) |ms| c.startTimer(ms);
    // 20.
    c.issueToAvailable();
}

// ============================================================================
// navigator.credentials.store() and preventSilentAccess()
// ============================================================================

/// CredentialsContainer.store(credential): "Store a Credential" (2.5.3).
pub fn store(container: *Instance, credential: *Instance) !JSValue {
    const window = currentWindow(container) orelse {
        return rejected(engine.currentRealm() orelse container.ctx, domFailure("NotSupportedError", "The global object has no associated Document."));
    };
    const realm = window.realm;
    _ = credential;
    // 3.
    if (!fullyActive(window.document)) return rejected(realm, domFailure("InvalidStateError", "The document is not fully active."));
    // 4. A PublicKeyCredential is not origin bound; Crane makes no other
    // Credential.
    // 7. credential's [[type]] among the active credential types.
    const registry = ceremoniesOf(realm) orelse return rejected(realm, domFailure("NotAllowedError", not_allowed_message));
    if (registry.active(realm)) return rejected(realm, domFailure("NotAllowedError", "A request is already pending."));
    // 6, 8.
    const ceremony = try Ceremony.create(registry, realm, .store);
    ceremony.document = window.document;
    ceremony.document_generation = runtime.SlabAllocator.generationOf(window.document);
    const promise = engine.retainValue(realm, ceremony.capability.promiseValue().?) catch |err| {
        ceremony.drop();
        return err;
    };
    // 9. In parallel: [[Store]]. WebAuthn 5.1.5 PublicKeyCredential's
    // [[Store]]: "Throw a NotSupportedError" - and Credential's default
    // [[Store]] throws it too.
    ceremony.fail(domFailure("NotSupportedError", "Storing this credential type is not supported."));
    return promise.take();
}

/// CredentialsContainer.preventSilentAccess(): "Prevent Silent Access"
/// (2.5.5) - for public key credentials it "will have no effect" (WebAuthn
/// 5.1): Crane's credential store keeps no other origin-bound credential.
pub fn preventSilentAccess(container: *Instance) !JSValue {
    const realm = engine.currentRealm() orelse container.ctx;
    const window = currentWindow(container) orelse return rejected(realm, domFailure("InvalidStateError", "The document is not fully active."));
    // 2.
    if (!fullyActive(window.document)) return rejected(window.realm, domFailure("InvalidStateError", "The document is not fully active."));
    // 3-5. The flag is set; p resolves with undefined.
    return (try engine.createResolvedPromise(window.realm, JSValue.jsUndefined)).take();
}

// ============================================================================
// PublicKeyCredential's static methods
// ============================================================================

/// WebAuthn 5.1.6 isUserVerifyingPlatformAuthenticatorAvailable(): in a
/// virtual environment, whether it has a user-verifying platform
/// authenticator (Chromium's HasVirtualUserVerifyingPlatformAuthenticator);
/// otherwise the platform's answer (none: false).
pub fn isUserVerifyingPlatformAuthenticatorAvailable(instance: *Instance) !JSValue {
    const realm = engine.currentRealm() orelse instance.ctx;
    const available = if (environmentOf(realm)) |env| env.hasUserVerifyingPlatformAuthenticator() else false;
    return (try engine.createResolvedPromise(realm, JSValue.fromBoolean(available))).take();
}

/// WebAuthn 5.1 isConditionalMediationAvailable(): PublicKeyCredential
/// overrides Credential's to resolve with true - its conditional get is
/// implemented (5.1.4.1 steps 3 and 20).
pub fn isConditionalMediationAvailable(instance: *Instance) !JSValue {
    const realm = engine.currentRealm() orelse instance.ctx;
    return (try engine.createResolvedPromise(realm, JSValue.fromBoolean(true))).take();
}

/// The capabilities and extensions getClientCapabilities() reports, in
/// ascending lexicographical order (5.1.7). An extension is reported true
/// when the client carries out its processing.
pub const Capability = struct { key: []const u8, value: bool };

pub fn clientCapabilities(realm: runtime.Context, out: *[capability_count]Capability) void {
    const env = environmentOf(realm);
    const uvpa = if (env) |e| e.hasUserVerifyingPlatformAuthenticator() else false;
    var passkey_platform = false;
    if (env) |e| {
        for (e.authenticators.items) |va| {
            if (va.model.attachment() == .platform and va.model.canVerifyUser() and va.model.canStoreDiscoverable()) passkey_platform = true;
        }
    }
    const entries = [capability_count]Capability{
        // false: 5.1.3 step 19 runs, but Crane has no password manager -
        // nothing through which the user recently consented to an
        // authentication - so a conditional create can only end with
        // NotAllowedError. Firefox reports false too (integrator ruling,
        // 2026-11-28 5:15 AM ET).
        .{ .key = "conditionalCreate", .value = false },
        .{ .key = "conditionalGet", .value = true },
        // The extensions whose client processing extensions.zig carries
        // out.
        .{ .key = "extension:credBlob", .value = true },
        .{ .key = "extension:credProps", .value = true },
        .{ .key = "extension:getCredBlob", .value = true },
        .{ .key = "extension:largeBlob", .value = true },
        .{ .key = "extension:minPinLength", .value = true },
        .{ .key = "extension:prf", .value = true },
        .{ .key = "hybridTransport", .value = false },
        .{ .key = "passkeyPlatformAuthenticator", .value = passkey_platform },
        .{ .key = "relatedOrigins", .value = false },
        .{ .key = "signalAllAcceptedCredentials", .value = true },
        .{ .key = "signalCurrentUserDetails", .value = true },
        .{ .key = "signalUnknownCredential", .value = true },
        .{ .key = "userVerifyingPlatformAuthenticator", .value = uvpa },
    };
    out.* = entries;
}

pub const capability_count = 15;

/// getClientCapabilities(): a promise for the record, as a JSON object
/// parsed in the realm.
pub fn getClientCapabilities(instance: *Instance) !JSValue {
    const realm = engine.currentRealm() orelse instance.ctx;
    var entries: [capability_count]Capability = undefined;
    clientCapabilities(realm, &entries);
    var text: std.ArrayListUnmanaged(u8) = .empty;
    defer text.deinit(realm.allocator);
    try text.append(realm.allocator, '{');
    for (entries, 0..) |entry, i| {
        if (i > 0) try text.append(realm.allocator, ',');
        try text.print(realm.allocator, "\"{s}\":{s}", .{ entry.key, if (entry.value) "true" else "false" });
    }
    try text.append(realm.allocator, '}');
    const record = try engine.parseJsonToValue(realm, text.items);
    defer record.release();
    return (try engine.createResolvedPromise(realm, record.value)).take();
}

// ============================================================================
// parseCreationOptionsFromJSON() and parseRequestOptionsFromJSON() - 5.1.8-9
// ============================================================================

pub const ParseError = options_json.Error || error{NotAllowedError};

/// A converter writing into the Browser's parse arena (`Ceremonies.parsed`).
pub fn parseConverter(instance: *Instance) ParseError!options_json.Converter {
    const realm = engine.currentRealm() orelse instance.ctx;
    const registry = ceremoniesOf(realm) orelse return error.NotAllowedError;
    return .{ .a = registry.parseArena() };
}

pub const parseCreationOptions = options_json.creationOptions;
pub const parseRequestOptions = options_json.requestOptions;
pub const ParseField = options_json.Field;

// ============================================================================
// The signal methods - WebAuthn 5.1.10
// ============================================================================

/// What the signal methods share: the relevant settings object's realm,
/// its Window, and an arena for the call.
const SignalCall = struct {
    realm: runtime.Context,
    global: *Instance,
    arena: std.heap.ArenaAllocator,

    fn begin(instance: *Instance) ?SignalCall {
        const window = currentWindow(instance) orelse return null;
        return .{ .realm = window.realm, .global = window.global, .arena = std.heap.ArenaAllocator.init(window.realm.allocator) };
    }

    fn end(self: *SignalCall) void {
        self.arena.deinit();
    }

    /// 5.1.10.1 "Asynchronous RP ID validation algorithm", steps 1-3:
    /// null when `rp` is a registrable domain suffix of, or equal to, the
    /// effective domain; else the SecurityError (Crane does not support
    /// related origin requests, step 3).
    fn validateRpId(self: *SignalCall, rp: []const u8) Error!?Failure {
        const a = self.arena.allocator();
        const origin = try originOf(a, self.global);
        const security = domFailure("SecurityError", "The relying party ID is not a registrable domain suffix of, nor equal to the current domain.");
        // 1.
        const effective = effectiveDomain(self.global, origin) orelse return security;
        if (!try rp_id.isValidDomain(a, effective)) return security;
        // 2.
        if (try rp_id.isRegistrableDomainSuffixOfOrEqualTo(a, rp, effective)) return null;
        // 3.
        return security;
    }

    /// The authenticators "presently available on this client platform":
    /// the tab's virtual authenticators.
    fn authenticators(self: *SignalCall) []const *virtual.VirtualAuthenticator {
        const tab_scope = runtime.TabScope.ofRealm(self.realm) orelse return &.{};
        const tab = (tabStateOf(tab_scope) catch null) orelse return &.{};
        const env = tab.environment orelse return &.{};
        return env.authenticators.items;
    }

    fn resolved(self: *SignalCall) !JSValue {
        return (try engine.createResolvedPromise(self.realm, JSValue.jsUndefined)).take();
    }
};

/// "base64url decoding" a signal method's Base64URLString: the encoding
/// exactly, with no padding (3, "Base64url Encoding"); null for an error.
fn signalDecode(a: Allocator, text: runtime.DOMString) Error!?[]u8 {
    return base64url.decodeUnpadded(a, text.asSlice()) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        error.Invalid => return null,
    };
}

// Each signal method runs its authenticator actions as soon as the RP ID
// is valid, before it returns, where the spec runs them "in parallel" upon
// p's fulfillment: so they reach the authenticators before any request
// the page makes after the call - the order a page sees in Chrome, which
// webauthn/signal-all-accepted-credentials.https.html relies on: it calls
// the method without awaiting it and asserts right after (Chrome 158 8/8,
// wpt.fyi fb385fbf9c). Nothing else can tell the two apart: the actions'
// results are never reported to the page.

/// PublicKeyCredential.signalUnknownCredential(options) (5.1.10.2).
pub fn signalUnknownCredential(instance: *Instance, options: dictionaries.UnknownCredentialOptions) !JSValue {
    var call = SignalCall.begin(instance) orelse return rejected(engine.currentRealm() orelse instance.ctx, domFailure("NotAllowedError", not_allowed_message));
    defer call.end();
    const a = call.arena.allocator();
    // 1.
    const id = (try signalDecode(a, options.credentialId)) orelse return rejected(call.realm, .{ .type_error = "Invalid base64url string for credentialId." });
    // 2.
    const rp = options.rpId.asSlice();
    if (try call.validateRpId(rp)) |failure| return rejected(call.realm, failure);
    // 3. The unknownCredentialId authenticator action on each.
    for (call.authenticators()) |va| {
        const credential = va.model.lookup(id) orelse continue;
        if (!std.mem.eql(u8, credential.rp_id, rp)) continue;
        _ = va.removeCredential(id);
    }
    // 4.
    return call.resolved();
}

/// PublicKeyCredential.signalAllAcceptedCredentials(options) (5.1.10.3).
pub fn signalAllAcceptedCredentials(instance: *Instance, options: dictionaries.AllAcceptedCredentialsOptions) !JSValue {
    var call = SignalCall.begin(instance) orelse return rejected(engine.currentRealm() orelse instance.ctx, domFailure("NotAllowedError", not_allowed_message));
    defer call.end();
    const a = call.arena.allocator();
    // 1.
    const user_id = (try signalDecode(a, options.userId)) orelse return rejected(call.realm, .{ .type_error = "Invalid base64url string for userId." });
    // 2.
    for (options.allAcceptedCredentialIds) |text| {
        _ = (try signalDecode(a, text)) orelse return rejected(call.realm, .{ .type_error = "Invalid base64url string for allAcceptedCredentialIds." });
    }
    // 3.
    const rp = options.rpId.asSlice();
    if (try call.validateRpId(rp)) |failure| return rejected(call.realm, failure);
    // 4. The allAcceptedCredentialIds authenticator action on each.
    for (call.authenticators()) |va| {
        // 3. credentials map[rpId, userId]: the discoverable credential.
        const id = discoverableCredentialId(va, rp, user_id) orelse continue;
        // 5. Not listed (by its base64url encoding): removed.
        const encoded = try base64url.encode(a, id);
        var listed = false;
        for (options.allAcceptedCredentialIds) |text| {
            if (std.mem.eql(u8, text.asSlice(), encoded)) listed = true;
        }
        if (!listed) _ = va.removeCredential(try a.dupe(u8, id));
        // 6. Nothing is hidden by this authenticator, so nothing to show.
    }
    // 5.
    return call.resolved();
}

/// PublicKeyCredential.signalCurrentUserDetails(options) (5.1.10.4).
pub fn signalCurrentUserDetails(instance: *Instance, options: dictionaries.CurrentUserDetailsOptions) !JSValue {
    var call = SignalCall.begin(instance) orelse return rejected(engine.currentRealm() orelse instance.ctx, domFailure("NotAllowedError", not_allowed_message));
    defer call.end();
    const a = call.arena.allocator();
    // 1.
    const user_id = (try signalDecode(a, options.userId)) orelse return rejected(call.realm, .{ .type_error = "Invalid base64url string for userId." });
    // 2.
    const rp = options.rpId.asSlice();
    if (try call.validateRpId(rp)) |failure| return rejected(call.realm, failure);
    // 3. The currentUserDetails authenticator action on each: the
    // credential at credentials map[rpId, userId] gets the new otherUI.
    for (call.authenticators()) |va| {
        if (discoverableCredentialId(va, rp, user_id) == null) continue;
        try va.updateUserDetails(rp, user_id, options.name.asSlice(), options.displayName.asSlice());
    }
    // 4.
    return call.resolved();
}

/// The ID of `va`'s credentials map[rpId, userHandle] entry - the
/// client-side discoverable credential for that RP and user (6.2's
/// credentials map holds only those) - or null.
fn discoverableCredentialId(va: *virtual.VirtualAuthenticator, rp: []const u8, user_id: []const u8) ?[]const u8 {
    for (va.model.credentials.items) |c| {
        if (!c.resident) continue;
        const handle = c.user_handle orelse continue;
        if (std.mem.eql(u8, c.rp_id, rp) and std.mem.eql(u8, handle, user_id)) return c.id;
    }
    return null;
}

// ============================================================================
// The objects a ceremony returns
// ============================================================================

/// What an AuthenticatorAttestationResponse is made with (construction
/// argument `attestation_response`; WebAuthn 5.2.1).
pub const AttestationResponseData = struct {
    attestation_object: []const u8,
    authenticator_data: []const u8,
    transports: []const []const u8,
    public_key: ?[]const u8,
    public_key_algorithm: i32,
};

/// What an AuthenticatorAssertionResponse is made with (construction
/// argument `assertion_response`; WebAuthn 5.2.2).
pub const AssertionResponseData = struct {
    authenticator_data: []const u8,
    signature: []const u8,
    user_handle: ?[]const u8,
};

/// A [SameObject] ArrayBuffer attribute: made on first read in the owner's
/// relevant realm, then held traced from the owner (its wrapper, or its
/// `VTable.trace_held_nodes` hook while it has none) and returned again.
pub const SameObjectBuffer = struct {
    hold: ?engine.TracedValueHold = null,

    /// The buffer, as a hold of its own for the binding (engine.Owned.take).
    pub fn get(self: *SameObjectBuffer, owner: *Instance, bytes: []const u8) !JSValue {
        if (self.hold == null) {
            const buffer = try engine.createArrayBuffer(owner.ctx, bytes);
            defer buffer.release();
            self.hold = try engine.keepValueTracedFor(owner, owner.ctx, buffer.value);
        }
        return (try engine.retainValue(owner.ctx, self.hold.?.value())).take();
    }

    pub fn trace(self: *const SameObjectBuffer, tracer: *engine.Tracer) void {
        if (self.hold) |h| h.trace(tracer);
    }

    pub fn release(self: *SameObjectBuffer) void {
        if (self.hold) |h| h.release();
        self.hold = null;
    }
};

/// A new ArrayBuffer holding `bytes` in `realm`, for the binding.
pub fn newArrayBuffer(realm: runtime.Context, bytes: []const u8) !JSValue {
    return (try engine.createArrayBuffer(realm, bytes)).take();
}

/// WebAuthn 5.1 toJSON(): RegistrationResponseJSON or
/// AuthenticationResponseJSON, every ArrayBuffer base64url encoded, members
/// in the order WebIDL converts a dictionary (lexicographic). Caller owns
/// the JSON text.
pub fn toJsonText(allocator: Allocator, record: *const CredentialRecord) ![]u8 {
    var out: std.Io.Writer.Allocating = .init(allocator);
    errdefer out.deinit();
    var s: std.json.Stringify = .{ .writer = &out.writer };
    var scratch_state = std.heap.ArenaAllocator.init(allocator);
    defer scratch_state.deinit();
    const a = scratch_state.allocator();
    const b64 = struct {
        fn of(arena: Allocator, bytes: []const u8) ![]const u8 {
            return base64url.encode(arena, bytes);
        }
    }.of;
    try s.beginObject();
    // authenticatorAttachment: present when the attribute is non-null.
    try s.objectField("authenticatorAttachment");
    try s.write(record.attachment.name());
    // clientExtensionResults: getClientExtensionResults() as an
    // AuthenticationExtensionsClientOutputsJSON - its members (appid,
    // appidExclude, credProps, largeBlob, prf, remoteClientDataJSON) in
    // order, each ArrayBuffer base64url encoded.
    const ext = record.extensions;
    try s.objectField("clientExtensionResults");
    try s.beginObject();
    if (ext.cred_props) |cred_props| {
        try s.objectField("credProps");
        try s.beginObject();
        if (cred_props.rk) |rk| {
            try s.objectField("rk");
            try s.write(rk);
        }
        try s.endObject();
    }
    if (ext.large_blob) |large_blob| {
        try s.objectField("largeBlob");
        try s.beginObject();
        if (large_blob.blob) |blob| {
            try s.objectField("blob");
            try s.write(try b64(a, blob));
        }
        if (large_blob.supported) |supported| {
            try s.objectField("supported");
            try s.write(supported);
        }
        if (large_blob.written) |written| {
            try s.objectField("written");
            try s.write(written);
        }
        try s.endObject();
    }
    if (ext.prf) |prf| {
        try s.objectField("prf");
        try s.beginObject();
        if (prf.enabled) |enabled| {
            try s.objectField("enabled");
            try s.write(enabled);
        }
        if (prf.first) |first| {
            try s.objectField("results");
            try s.beginObject();
            try s.objectField("first");
            try s.write(try b64(a, first));
            if (prf.second) |second| {
                try s.objectField("second");
                try s.write(try b64(a, second));
            }
            try s.endObject();
        }
        try s.endObject();
    }
    try s.endObject();
    try s.objectField("id");
    try s.write(try b64(a, record.raw_id));
    try s.objectField("rawId");
    try s.write(try b64(a, record.raw_id));
    try s.objectField("response");
    try s.beginObject();
    switch (record.kind) {
        .attestation => {
            try s.objectField("attestationObject");
            try s.write(try b64(a, record.attestation_object));
            try s.objectField("authenticatorData");
            try s.write(try b64(a, record.authenticator_data));
            try s.objectField("clientDataJSON");
            try s.write(try b64(a, record.client_data_json));
            // publicKey: getPublicKey(), missing when it is null.
            if (record.public_key) |key| {
                try s.objectField("publicKey");
                try s.write(try b64(a, key));
            }
            try s.objectField("publicKeyAlgorithm");
            try s.write(record.public_key_algorithm);
            try s.objectField("transports");
            try s.write(record.transports);
        },
        .assertion => {
            try s.objectField("authenticatorData");
            try s.write(try b64(a, record.authenticator_data));
            try s.objectField("clientDataJSON");
            try s.write(try b64(a, record.client_data_json));
            try s.objectField("signature");
            try s.write(try b64(a, record.signature));
            if (record.user_handle) |handle| {
                try s.objectField("userHandle");
                try s.write(try b64(a, handle));
            }
        },
    }
    try s.endObject();
    try s.objectField("type");
    try s.write("public-key");
    try s.endObject();
    return out.toOwnedSlice();
}

/// A deep copy of `record` in `allocator` (an arena: the copy is freed with
/// it).
pub fn copyRecord(allocator: Allocator, record: *const CredentialRecord) Allocator.Error!CredentialRecord {
    var copy = record.*;
    copy.raw_id = try allocator.dupe(u8, record.raw_id);
    copy.client_data_json = try allocator.dupe(u8, record.client_data_json);
    copy.attestation_object = try allocator.dupe(u8, record.attestation_object);
    const transports = try allocator.alloc([]const u8, record.transports.len);
    for (record.transports, transports) |t, *slot| slot.* = try allocator.dupe(u8, t);
    copy.transports = transports;
    copy.public_key = if (record.public_key) |k| try allocator.dupe(u8, k) else null;
    copy.authenticator_data = try allocator.dupe(u8, record.authenticator_data);
    copy.signature = try allocator.dupe(u8, record.signature);
    copy.user_handle = if (record.user_handle) |h| try allocator.dupe(u8, h) else null;
    copy.extensions = try record.extensions.copy(allocator);
    return copy;
}
