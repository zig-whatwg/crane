//! The storage event across the Browsers of a Profile (lane conc1 B3, GH
//! #208; tmp/plans/conc1-design.md section 10, rulings conc1-20/21).
//!
//! HTML 12.2.1 "broadcast": "3. Let remoteStorages be all Storage objects
//! excluding storage whose type is storage's type, [whose] relevant settings
//! object's origin is same origin with storage's ... 4. For each
//! remoteStorage of remoteStorages: queue a global task on the DOM
//! manipulation task source given remoteStorage's relevant global object to
//! fire an event named storage". All Storage objects of the user agent: a
//! Browser that shares its Profile's local storage (storage.UserAgentStorage
//! `shared`) has other Browsers' Windows among them, each on its own thread.
//!
//! The changing Browser fires at its own Windows as before (the Storage
//! implementation's broadcast) and tells every other Browser of the Profile
//! (`tellOthers`), through the storage's hearers: each Browser's `Relay`
//! copies the change and posts it to its own Browser's task sink; there, on
//! the Browser's window thread, `fire` - the Storage implementation's step,
//! installed at process start (no other code names the implementation) -
//! queues the global task on the DOM manipulation task source at each of
//! that Browser's Windows whose storage key is the area's (step 4), as
//! Chromium's StorageArea dispatches to the frames of each renderer that
//! holds the area (third_party/blink/renderer/modules/storage/
//! storage_area.cc, StorageArea::KeyChanged from the browser process's
//! StorageAreaImpl observers).
//! lint-impls: hook for Storage

const std = @import("std");
const Allocator = std.mem.Allocator;
const runtime = @import("runtime");
const storage = @import("storage");
const Hook = @import("hook.zig").Hook;
const invariant = @import("invariant");

const UserAgentStorage = storage.UserAgentStorage;

/// A shared area's change, copied for one other Browser (OWNED).
pub const Change = struct {
    allocator: Allocator,
    key: ?[]u8 = null,
    old_value: ?[]u8 = null,
    new_value: ?[]u8 = null,
    url: []u8 = &.{},
    storage_key: storage.StorageKey,

    fn create(allocator: Allocator, from: *const UserAgentStorage.Change) !*Change {
        const self = try allocator.create(Change);
        errdefer allocator.destroy(self);
        var storage_key = try from.storage_key.clone(allocator);
        errdefer storage_key.deinit();
        self.* = .{ .allocator = allocator, .storage_key = storage_key };
        errdefer self.freeParts();
        if (from.key) |v| self.key = try allocator.dupe(u8, v);
        if (from.old_value) |v| self.old_value = try allocator.dupe(u8, v);
        if (from.new_value) |v| self.new_value = try allocator.dupe(u8, v);
        self.url = try allocator.dupe(u8, from.url);
        return self;
    }

    fn freeParts(self: *Change) void {
        if (self.key) |v| self.allocator.free(v);
        if (self.old_value) |v| self.allocator.free(v);
        if (self.new_value) |v| self.allocator.free(v);
        self.allocator.free(self.url);
        self.storage_key.deinit();
    }

    fn destroy(self: *Change) void {
        self.freeParts();
        self.allocator.destroy(self);
    }
};

/// The Storage implementation's step: fire the storage event for `change`
/// at `scope`'s Browser's Windows whose storage key is the change's - each
/// by a global task on the DOM manipulation task source (HTML 12.2.1
/// broadcast step 4). On that Browser's window thread; `change` BORROWED.
pub const Fire = *const fn (scope: *runtime.BrowserScope, change: *const Change) void;

var fire_steps: Hook(?Fire) = .init(null);

/// The Storage implementation's `installHooks`, at process start.
pub fn installFire(steps: Fire) void {
    fire_steps.install(steps);
}

/// One Browser's hearer of its Profile's shared local storage: a supplement
/// of the Browser's scope (renderer-owned), hearing from `hearIn` until its
/// Browser's end.
pub const Relay = struct {
    /// Thread-safe: a copy is made on the changing Browser's thread and
    /// freed on this one's.
    allocator: Allocator,
    /// The storage heard, while it is.
    heard: ?*UserAgentStorage = null,
    /// This Browser's scope and its window thread's task sink (retained).
    scope: ?*runtime.BrowserScope = null,
    sink: ?*runtime.TaskSink = null,
    hearer: UserAgentStorage.Hearer = .{ .context = undefined, .changed = &changed },

    pub fn init(allocator: Allocator) Relay {
        return .{ .allocator = allocator };
    }

    /// Browser.init's, for a Browser made with a Profile: `user_agent_storage`
    /// (its Profile's, shared) tells this Browser, through `sink` - its
    /// window thread's - of every change another Browser makes.
    pub fn hearIn(self: *Relay, user_agent_storage: *UserAgentStorage, scope: *runtime.BrowserScope, sink: *runtime.TaskSink) void {
        invariant.assert(self.heard == null, @src());
        self.scope = scope;
        self.sink = sink.retain();
        self.hearer.context = self;
        self.heard = user_agent_storage;
        user_agent_storage.hear(&self.hearer);
    }

    /// Stop hearing: Browser.deinit's, before its event loop and its sink
    /// end. Once it returns no change reaches this Browser.
    pub fn stop(self: *Relay) void {
        if (self.heard) |heard| heard.stopHearing(&self.hearer);
        self.heard = null;
        if (self.sink) |sink| sink.release();
        self.sink = null;
    }

    pub fn deinit(self: *Relay) void {
        self.stop();
    }

    /// The hearer's hook, on the changing Browser's thread: a copy of the
    /// change, posted to this Browser's window thread.
    fn changed(context: *anyopaque, change: *const UserAgentStorage.Change) void {
        const self: *Relay = @ptrCast(@alignCast(context));
        const sink = self.sink orelse return;
        const copy = Change.create(self.allocator, change) catch return;
        const task = self.allocator.create(Posted) catch return copy.destroy();
        task.* = .{ .relay = self, .change = copy };
        _ = sink.post(.{ .run = Posted.run, .drop = Posted.drop, .data = task, .source = .dom_manipulation });
    }
};

/// A change on its way to a Browser's window thread.
const Posted = struct {
    relay: *Relay,
    change: *Change,

    fn run(data: ?*anyopaque) void {
        const self: *Posted = @ptrCast(@alignCast(data orelse return));
        defer self.destroy();
        const scope = self.relay.scope orelse return;
        if (fire_steps.get()) |steps| steps(scope, self.change);
    }

    fn drop(data: ?*anyopaque) void {
        const self: *Posted = @ptrCast(@alignCast(data orelse return));
        self.destroy();
    }

    fn destroy(self: *Posted) void {
        const allocator = self.change.allocator;
        self.change.destroy();
        allocator.destroy(self);
    }
};

/// Tell every other Browser of `realm`'s Profile of `change` to a shared
/// area: the Storage implementation's, after it fired at its own Browser's
/// Windows. Nothing for a Browser that hears no shared storage.
pub fn tellOthers(realm: runtime.Context, user_agent_storage: *UserAgentStorage, change: *const UserAgentStorage.Change) void {
    const scope = realm.browserScope() orelse return;
    const relay = scope.existing(Relay);
    user_agent_storage.tell(if (relay) |r| &r.hearer else null, change);
}

/// `realm`'s Browser's own hearer of its Profile's shared storage (its
/// Relay's), or null: kept by a Storage object from its getter, so a write
/// tells the others with no scope lookup (GH #413, #413-5b).
pub fn ownHearerOf(realm: runtime.Context) ?*const UserAgentStorage.Hearer {
    const scope = realm.browserScope() orelse return null;
    const relay = scope.existing(Relay) orelse return null;
    return &relay.hearer;
}

/// `tellOthers` from a Browser whose hearer is `own`: nothing when no other
/// Browser hears the storage - one atomic load (UserAgentStorage
/// hearersCount; #413-5b).
pub fn tellOthersFrom(user_agent_storage: *UserAgentStorage, own: ?*const UserAgentStorage.Hearer, change: *const UserAgentStorage.Change) void {
    const hearers = user_agent_storage.hearersCount();
    if (hearers == 0 or (hearers == 1 and own != null)) return;
    user_agent_storage.tell(own, change);
}
