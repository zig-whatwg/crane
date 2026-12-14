//! Virtual authenticators (WebAuthn 11.2) and the Virtual Authenticator
//! Database they are stored in, kept per tab.
//!
//! WHERE THE DATABASE LIVES (integrator ruling, 2026-11-28 3:24 AM ET): one
//! environment per tab - a top-level traversable and every frame in it - as
//! Chromium keeps one VirtualAuthenticatorManagerImpl per FrameTreeNode
//! that covers the node's descendants (content/browser/webauth/
//! authenticator_environment.cc: EnableVirtualAuthenticatorFor,
//! MaybeGetVirtualAuthenticatorManager walking up `parent()`). Firefox keeps
//! one test service per parent process and WebKit one
//! VirtualAuthenticatorManager per WebsiteDataStore; no WPT file can see the
//! scope, and the CDP WebAuthn domain's semantics are Chromium's alone.
//!
//! ONE AUTHENTICATOR FOR EVERY DRIVER: a tab's environment is the same
//! object for the CDP WebAuthn domain on a page session of the tab
//! (WebAuthn.enable makes it, WebAuthn.disable and the session's end end
//! it: webauthn_handler.cc Enable/Disable), for the WebDriver extension
//! commands on a session whose current top-level browsing context is the
//! tab (each enables it first, as chromedriver's ExecuteWebAuthnCommand
//! sends WebAuthn.enable), and for the WPT runner's test_driver, which is a
//! WebDriver remote end (automation.zig). While a tab has an environment,
//! its ceremonies see only its virtual authenticators (Chromium's
//! environment replaces the discovery factory).
//!
//! THREADS: a tab's state is the Browser's window thread's (runtime
//! TabScope); every driver reaches it there.

const std = @import("std");
const invariant = @import("invariant");
const Allocator = std.mem.Allocator;
const authenticator = @import("authenticator.zig");
const keys = @import("keys.zig");

pub const Authenticator = authenticator.Authenticator;
pub const Credential = authenticator.Credential;
pub const Options = authenticator.Options;
pub const Random = keys.Random;

/// What a virtual authenticator tells its observer - the CDP session that
/// added it (Chromium's WebAuthnHandler observes the authenticators it
/// added, webauthn_handler.cc AddVirtualAuthenticator).
pub const Event = union(enum) {
    credential_added: *const Credential,
    credential_asserted: *const Credential,
    credential_updated: *const Credential,
    credential_deleted: []const u8,
    /// The authenticator is about to end; the observer forgets it.
    removed,
};

pub const Observer = struct {
    context: *anyopaque,
    notify: *const fn (context: *anyopaque, authenticator: *VirtualAuthenticator, event: Event) void,

    pub fn eql(a: Observer, b: Observer) bool {
        return a.context == b.context and a.notify == b.notify;
    }
};

pub const VirtualAuthenticator = struct {
    /// WebAuthn 11.2 authenticatorId: a lowercase version 4 UUID, as
    /// Chromium's unique_id (virtual_authenticator.cc), within the 48
    /// unreserved characters the spec allows.
    id: [36]u8,
    model: Authenticator,
    observer: ?Observer = null,

    pub fn idText(self: *const VirtualAuthenticator) []const u8 {
        return &self.id;
    }

    pub fn notify(self: *VirtualAuthenticator, event: Event) void {
        if (self.observer) |o| o.notify(o.context, self, event);
    }

    /// authenticatorMakeCredential, telling the observer of a new
    /// credential (Chromium's OnCredentialCreated).
    pub fn makeCredential(self: *VirtualAuthenticator, random: Random, input: authenticator.MakeCredentialInput) Allocator.Error!authenticator.MakeCredentialResult {
        const result = try self.model.makeCredential(random, input);
        if (result == .ok) self.notify(.{ .credential_added = result.ok.credential });
        return result;
    }

    /// authenticatorGetAssertion, telling the observer (OnAssertion).
    pub fn getAssertion(self: *VirtualAuthenticator, input: authenticator.GetAssertionInput) Allocator.Error!authenticator.GetAssertionResult {
        const result = try self.model.getAssertion(input);
        if (result == .ok) self.notify(.{ .credential_asserted = result.ok.credential });
        return result;
    }

    /// Removes a credential, telling the observer (Chromium's
    /// RemoveRegistration notifies OnCredentialDeleted).
    pub fn removeCredential(self: *VirtualAuthenticator, id: []const u8) bool {
        if (self.model.lookup(id) == null) return false;
        self.notify(.{ .credential_deleted = id });
        return self.model.remove(id);
    }

    /// Removes every credential, telling the observer of each
    /// (ClearRegistrations).
    pub fn clearCredentials(self: *VirtualAuthenticator) void {
        while (self.model.credentials.items.len > 0) {
            const c = self.model.credentials.items[0];
            self.notify(.{ .credential_deleted = c.id });
            _ = self.model.remove(c.id);
        }
    }

    /// WebAuthn 5.1.10.4 signalCurrentUserDetails' authenticator step: the
    /// name and display name of every credential of `rp_id` and `user_id`
    /// (Chromium's UpdateUserDetails, which notifies OnCredentialUpdated).
    pub fn updateUserDetails(self: *VirtualAuthenticator, rp_id: []const u8, user_id: []const u8, name: []const u8, display_name: []const u8) Allocator.Error!void {
        const a = self.model.allocator;
        for (self.model.credentials.items) |c| {
            const handle = c.user_handle orelse continue;
            if (!std.mem.eql(u8, c.rp_id, rp_id) or !std.mem.eql(u8, handle, user_id)) continue;
            const new_name = try a.dupe(u8, name);
            errdefer a.free(new_name);
            const new_display = try a.dupe(u8, display_name);
            a.free(c.user_name);
            a.free(c.user_display_name);
            c.user_name = new_name;
            c.user_display_name = new_display;
            self.notify(.{ .credential_updated = c });
        }
    }

    fn destroy(self: *VirtualAuthenticator, allocator: Allocator) void {
        self.notify(.removed);
        self.model.deinit();
        allocator.destroy(self);
    }
};

/// A ceremony waiting on its tab's authenticators: told of one that becomes
/// available (5.1.3 step 22, 5.1.4.1 step 20, "If an authenticator becomes
/// available"), and when the tab's state ends under it.
pub const Waiter = struct {
    context: *anyopaque,
    became_available: *const fn (context: *anyopaque, authenticator: *VirtualAuthenticator) void,
    tab_ended: *const fn (context: *anyopaque) void,
};

/// The Virtual Authenticator Database of one environment.
pub const Environment = struct {
    allocator: Allocator,
    random: Random,
    /// CDP WebAuthn.enable's enableUI (Crane shows no UI; kept for
    /// Chromium's semantics).
    enable_ui: bool = false,
    authenticators: std.ArrayListUnmanaged(*VirtualAuthenticator) = .empty,

    fn create(allocator: Allocator, random: Random, enable_ui: bool) Allocator.Error!*Environment {
        const self = try allocator.create(Environment);
        self.* = .{ .allocator = allocator, .random = random, .enable_ui = enable_ui };
        return self;
    }

    fn destroy(self: *Environment) void {
        for (self.authenticators.items) |va| va.destroy(self.allocator);
        self.authenticators.deinit(self.allocator);
        self.allocator.destroy(self);
    }

    pub fn find(self: *const Environment, id: []const u8) ?*VirtualAuthenticator {
        for (self.authenticators.items) |va| if (std.mem.eql(u8, &va.id, id)) return va;
        return null;
    }

    /// Whether one of its authenticators has the "internal" transport
    /// (Chromium allows one per environment: kAlreadyHasInternalAuthenticator).
    pub fn hasInternal(self: *const Environment) bool {
        for (self.authenticators.items) |va| if (va.model.options.transport == .internal) return true;
        return false;
    }

    /// WebAuthn 5.1.6 in a virtual environment: a user-verifying platform
    /// authenticator is there (Chromium's
    /// HasVirtualUserVerifyingPlatformAuthenticator: attachment platform and
    /// has user verification).
    pub fn hasUserVerifyingPlatformAuthenticator(self: *const Environment) bool {
        for (self.authenticators.items) |va| {
            if (va.model.attachment() == .platform and va.model.canVerifyUser()) return true;
        }
        return false;
    }
};

/// A tab's WebAuthn state: its environment, when one is enabled, and the
/// ceremonies waiting on its authenticators. Kept in the tab's scope
/// (runtime.TabScope slot `virtual_authenticators`) and ended with it.
pub const TabState = struct {
    allocator: Allocator,
    environment: ?*Environment = null,
    waiters: std.ArrayListUnmanaged(Waiter) = .empty,

    pub fn init(allocator: Allocator) TabState {
        return .{ .allocator = allocator };
    }

    /// The tab ended: its environment ends, and each waiter forgets it.
    pub fn deinit(self: *TabState) void {
        const waiters = self.waiters;
        self.waiters = .empty;
        for (waiters.items) |w| w.tab_ended(w.context);
        var list = waiters;
        list.deinit(self.allocator);
        if (self.environment) |env| env.destroy();
        self.environment = null;
    }

    /// What a tab's virtual environment holds, copied into `allocator`: what a
    /// crashed tab's reload restores (`restore`; GH #420 - Chrome keeps
    /// virtual authenticators and their credentials in the browser across a
    /// renderer's crash). Null: no environment.
    pub fn snapshot(self: *const TabState, allocator: Allocator) Allocator.Error!?Snapshot {
        const env = self.environment orelse return null;
        var kept: Snapshot = .{ .enable_ui = env.enable_ui };
        errdefer kept.deinit(allocator);
        for (env.authenticators.items) |va| {
            var model = try va.model.clone(allocator);
            errdefer model.deinit();
            try kept.authenticators.append(allocator, .{ .id = va.id, .model = model });
        }
        return kept;
    }

    /// The environment `kept` describes, enabled again with its
    /// authenticators (their ids and credentials), each taken from it.
    pub fn restore(self: *TabState, random: Random, kept: *Snapshot, allocator: Allocator) Allocator.Error!void {
        const env = try self.enable(random, kept.enable_ui);
        while (kept.authenticators.items.len > 0) {
            const item = kept.authenticators.items[0];
            const va = try self.allocator.create(VirtualAuthenticator);
            errdefer self.allocator.destroy(va);
            var model = item.model.clone(self.allocator) catch |err| return err;
            errdefer model.deinit();
            va.* = .{ .id = item.id, .model = model };
            try env.authenticators.append(self.allocator, va);
            var gone = kept.authenticators.orderedRemove(0);
            gone.model.deinit();
        }
        _ = allocator;
    }

    pub const Snapshot = struct {
        enable_ui: bool = false,
        authenticators: std.ArrayListUnmanaged(struct { id: [36]u8, model: Authenticator }) = .empty,

        pub fn deinit(self: *Snapshot, allocator: Allocator) void {
            for (self.authenticators.items) |*a| a.model.deinit();
            self.authenticators.deinit(allocator);
            self.* = .{};
        }
    };

    /// CDP WebAuthn.enable / the WebDriver extension's implicit enable:
    /// the environment, made when there is none (Chromium's
    /// EnableVirtualAuthenticatorFor "does not have any effect if the node
    /// already has the virtual environment enabled").
    pub fn enable(self: *TabState, random: Random, enable_ui: bool) Allocator.Error!*Environment {
        if (self.environment) |env| return env;
        self.environment = try Environment.create(self.allocator, random, enable_ui);
        return self.environment.?;
    }

    /// CDP WebAuthn.disable: the environment ends with its authenticators
    /// and their credentials.
    pub fn disable(self: *TabState) void {
        const env = self.environment orelse return;
        self.environment = null;
        env.destroy();
    }

    /// WebAuthn 11.3 steps 7-9: a new virtual authenticator with a fresh
    /// authenticatorId, stored in the environment; waiting ceremonies hear
    /// of it.
    pub fn addAuthenticator(self: *TabState, env: *Environment, options: Options) Allocator.Error!*VirtualAuthenticator {
        invariant.assert(self.environment == env, @src());
        const va = try self.allocator.create(VirtualAuthenticator);
        errdefer self.allocator.destroy(va);
        va.* = .{ .id = undefined, .model = Authenticator.init(self.allocator, options) };
        var bytes: [16]u8 = undefined;
        env.random.fill(&bytes);
        formatUuid(bytes, &va.id);
        try env.authenticators.append(self.allocator, va);
        // A waiter can settle and leave the list as it hears: tell the ones
        // waiting now, from a copy.
        const waiting = try self.allocator.dupe(Waiter, self.waiters.items);
        defer self.allocator.free(waiting);
        for (waiting) |w| {
            if (!self.isWaiting(w.context)) continue;
            w.became_available(w.context, va);
        }
        return va;
    }

    /// WebAuthn 11.4 step 2: removes the authenticator with `id`; whether
    /// there was one.
    pub fn removeAuthenticator(self: *TabState, id: []const u8) bool {
        const env = self.environment orelse return false;
        for (env.authenticators.items, 0..) |va, i| {
            if (!std.mem.eql(u8, &va.id, id)) continue;
            _ = env.authenticators.orderedRemove(i);
            va.destroy(self.allocator);
            return true;
        }
        return false;
    }

    fn isWaiting(self: *const TabState, context: *anyopaque) bool {
        for (self.waiters.items) |w| if (w.context == context) return true;
        return false;
    }

    pub fn addWaiter(self: *TabState, waiter: Waiter) Allocator.Error!void {
        try self.waiters.append(self.allocator, waiter);
    }

    pub fn removeWaiter(self: *TabState, context: *anyopaque) void {
        for (self.waiters.items, 0..) |w, i| {
            if (w.context == context) {
                _ = self.waiters.orderedRemove(i);
                return;
            }
        }
    }
};

/// WebCrypto 10.1.2 steps 3-5's text form of a version 4 UUID.
pub fn formatUuid(random_bytes: [16]u8, out: *[36]u8) void {
    var value = random_bytes;
    value[6] = (value[6] & 0x0f) | 0x40;
    value[8] = (value[8] & 0x3f) | 0x80;
    const hex = "0123456789abcdef";
    var o: usize = 0;
    for (value, 0..) |byte, i| {
        if (i == 4 or i == 6 or i == 8 or i == 10) {
            out[o] = '-';
            o += 1;
        }
        out[o] = hex[byte >> 4];
        out[o + 1] = hex[byte & 0x0f];
        o += 2;
    }
}

// ============================================================================
// Tests
// ============================================================================

const Recorder = struct {
    events: std.ArrayListUnmanaged([]const u8) = .empty,

    fn observer(self: *Recorder) Observer {
        return .{ .context = self, .notify = record };
    }

    fn record(context: *anyopaque, va: *VirtualAuthenticator, event: Event) void {
        _ = va;
        const self: *Recorder = @ptrCast(@alignCast(context));
        self.events.append(std.testing.allocator, @tagName(event)) catch {};
    }
};

test "an environment adds, finds and removes authenticators; disable ends them" {
    const a = std.testing.allocator;
    var stream: keys.TestRandom = .{ .seed = 20 };
    var tab = TabState.init(a);
    defer tab.deinit();
    const env = try tab.enable(stream.random(), false);
    try std.testing.expect(env == try tab.enable(stream.random(), true));
    const one = try tab.addAuthenticator(env, .{ .protocol = .ctap2, .transport = .internal, .has_user_verification = true });
    const two = try tab.addAuthenticator(env, .{ .protocol = .u2f, .transport = .usb });
    try std.testing.expect(!std.mem.eql(u8, &one.id, &two.id));
    try std.testing.expectEqual(@as(u8, '4'), one.id[14]);
    try std.testing.expect(env.find(&one.id) == one);
    try std.testing.expect(env.hasInternal());
    try std.testing.expect(env.hasUserVerifyingPlatformAuthenticator());
    try std.testing.expect(tab.removeAuthenticator(&one.id));
    try std.testing.expect(!tab.removeAuthenticator(&one.id));
    try std.testing.expect(!env.hasInternal());
    tab.disable();
    try std.testing.expect(tab.environment == null);
}

test "the observer hears of created, asserted and deleted credentials and of the end" {
    const a = std.testing.allocator;
    var stream: keys.TestRandom = .{ .seed = 21 };
    var tab = TabState.init(a);
    defer tab.deinit();
    const env = try tab.enable(stream.random(), false);
    var recorder: Recorder = .{};
    defer recorder.events.deinit(a);
    const va = try tab.addAuthenticator(env, .{ .protocol = .ctap2 });
    va.observer = recorder.observer();
    var hash: [32]u8 = @splat(1);
    var made = (try va.makeCredential(env.random, .{
        .client_data_hash = hash,
        .rp_id = "example.com",
        .user_id = "u",
        .require_resident_key = false,
        .require_user_verification = false,
        .algorithms = &.{-7},
    })).ok;
    defer made.deinit(a);
    hash[0] = 2;
    var got = (try va.getAssertion(.{ .rp_id = "example.com", .client_data_hash = hash, .allow = &.{.{ .id = made.credential_id }}, .require_user_verification = false })).ok;
    defer got.deinit(a);
    try va.updateUserDetails("example.com", "u", "new name", "New Name");
    try std.testing.expectEqualStrings("new name", va.model.credentials.items[0].user_name);
    try std.testing.expect(va.removeCredential(made.credential_id));
    tab.disable();
    const want = [_][]const u8{ "credential_added", "credential_asserted", "credential_updated", "credential_deleted", "removed" };
    try std.testing.expectEqual(want.len, recorder.events.items.len);
    for (want, recorder.events.items) |w, got_event| try std.testing.expectEqualStrings(w, got_event);
}

const WaiterProbe = struct {
    available: usize = 0,
    ended: bool = false,

    fn waiter(self: *WaiterProbe) Waiter {
        return .{ .context = self, .became_available = becameAvailable, .tab_ended = tabEnded };
    }
    fn becameAvailable(context: *anyopaque, va: *VirtualAuthenticator) void {
        _ = va;
        const self: *WaiterProbe = @ptrCast(@alignCast(context));
        self.available += 1;
    }
    fn tabEnded(context: *anyopaque) void {
        const self: *WaiterProbe = @ptrCast(@alignCast(context));
        self.ended = true;
    }
};

test "waiters hear of new authenticators and of the tab's end" {
    const a = std.testing.allocator;
    var stream: keys.TestRandom = .{ .seed = 22 };
    var probe: WaiterProbe = .{};
    var removed: WaiterProbe = .{};
    {
        var tab = TabState.init(a);
        defer tab.deinit();
        try tab.addWaiter(probe.waiter());
        try tab.addWaiter(removed.waiter());
        tab.removeWaiter(&removed);
        const env = try tab.enable(stream.random(), false);
        _ = try tab.addAuthenticator(env, .{});
        try std.testing.expectEqual(@as(usize, 1), probe.available);
    }
    try std.testing.expect(probe.ended);
    try std.testing.expect(!removed.ended);
    try std.testing.expectEqual(@as(usize, 0), removed.available);
}

test "a tab's virtual environment survives a snapshot and its restore: the same authenticator ids and credentials (GH #420)" {
    const allocator = std.testing.allocator;
    var stream: keys.TestRandom = .{ .seed = 420 };
    var tab = TabState.init(allocator);
    defer tab.deinit();
    const env = try tab.enable(stream.random(), false);
    const va = try tab.addAuthenticator(env, .{ .has_resident_key = true });
    const credential = try allocator.create(authenticator.Credential);
    credential.* = .{ .id = try allocator.dupe(u8, "cred-1"), .key = undefined, .rp_id = try allocator.dupe(u8, "example.test"), .user_handle = null, .user_name = try allocator.dupe(u8, "u"), .user_display_name = try allocator.dupe(u8, "U"), .resident = true, .sign_count = 3, .backup_eligible = false, .backup_state = false };
    @memset(std.mem.asBytes(&credential.key), 7);
    try va.model.credentials.append(allocator, credential);
    var kept = (try tab.snapshot(allocator)).?;
    defer kept.deinit(allocator);
    var other = TabState.init(allocator);
    defer other.deinit();
    try other.restore(stream.random(), &kept, allocator);
    const restored = other.environment.?.authenticators.items;
    try std.testing.expectEqual(@as(usize, 1), restored.len);
    try std.testing.expectEqualStrings(&va.id, &restored[0].id);
    try std.testing.expectEqualStrings("cred-1", restored[0].model.credentials.items[0].id);
    try std.testing.expectEqual(@as(?u32, 3), restored[0].model.credentials.items[0].sign_count);
}
