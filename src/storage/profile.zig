//! A Browser's profile directory, as its local storage persists there (the
//! user's ruling D6, 2026-11-21: Puppeteer's and Playwright's
//! --user-data-dir fully supported; lane prof1). Made only for a Browser
//! given a profile directory (`UserAgentStorage.attachProfile`, from
//! src/browser/profile_stores.zig at Browser.init); a Browser with none has
//! no Profile and keeps every storage area in memory, exactly as before.
//!
//! localStorage: the store "local_storage" (docs/platform-protocol.md 6.6:
//! kit/sqlite under the profile), one record per item, keyed by the
//! area's storage key (StorageKey.serialize) ++ 0x00 ++ the item's key, so
//! an area's items are one key range. An area is read from it when its
//! shelf is first obtained (`load`) - found empty, with nothing made, while
//! the profile has no store, which the first commit makes (readInto, as
//! Firefox and Safari do) - and its changes are written back in
//! batches, as Chromium's storage service commits (BSD; reproduced, not
//! copied - components/services/storage/dom_storage/storage_area_impl.cc
//! and local_storage_impl.cc, Copyright 2016 The Chromium Authors):
//!
//! - The in-memory map is the truth for script. A change records its key
//!   in the area's CommitBatch before the map changes (StorageAreaImpl::Put
//!   / Delete: CreateCommitBatchIfNeeded, then the key into `changed_keys`,
//!   then the map); clear() sets `clear_all_first` and forgets the keys
//!   (DeleteAll). A commit reads each changed key's value from the map then
//!   (CollectCommit): present, it is written; absent, deleted.
//! - The batch's creation arms its commit (StartCommitTimer) after
//!   ComputeCommitDelay: the largest of the default delay (local_storage_
//!   impl.cc kCommitDefaultDelaySecs, 5 s: "Delay for a moment after a value
//!   is set in anticipation of other values being set, so changes are
//!   batched") and what two rate limiters need - kMaxCommitsPerHour, 60, and
//!   kMaxBytesPerHour, one area's quota ("To avoid excessive IO we apply
//!   limits to the amount of data being written and the frequency of
//!   writes"; Chrome's is its kPerStorageAreaQuota, 10 MiB, Crane's the
//!   localStorage endpoint's quota, 5 MiB, Storage 4.5's registered
//!   endpoints), each over the hour since the area was made
//!   (StorageAreaImpl::RateLimiter).
//! - The Browser's end commits every pending batch at once
//!   (LocalStorageImpl::ShutDown: "Flush any uncommitted data", each area's
//!   ScheduleImmediateCommit): `flush`, from Browser.deinit, while the
//!   platform state lives.
//! - A failed commit drops its batch - the map keeps the values - and is
//!   reported (StorageAreaImpl::OnCommitComplete -> delegate DidCommit ->
//!   LocalStorageImpl::OnCommitResult): Crane logs it where Chrome records
//!   UMA, and counts consecutive failures; past kCommitErrorThreshold, 8
//!   (dom_storage_constants.h: "After this many consecutive commit errors
//!   we'll throw away the entire database"), the store is deleted and made
//!   again, once (tried_to_recover_from_commit_errors_), and a success
//!   resets the count. Chrome then drops its areas, which reload from the
//!   empty database; Crane rewrites every live area from its map instead,
//!   so a page keeps seeing what it stored, as a Chrome page does through
//!   its renderer's cached copy.
//! - A failed READ of an area detaches it from the store, as
//!   StorageAreaImpl::OnMapLoaded does ("nothing will be persisted"): the
//!   area lives for the Browser in memory, and it is logged.
//!
//! sessionStorage is not persisted: no browser gives it back after a
//! restart except through session restore, which headless Crane does not
//! do. Chromium keeps it on disk only for session restore and deletes, at
//! startup, every namespace no restored window claims
//! (components/services/storage/dom_storage/session_storage_impl.cc
//! SessionStorageImpl::ScavengeUnusedNamespaces; a namespace is protected
//! from the scavenge only when it is persisted for a window being
//! restored); Firefox restores it only with its session store's windows
//! (browser/components/sessionstore, SessionStore's per-tab storage
//! collection); Safari keeps it per page (WebKit's SessionStorageManager,
//! a namespace per WebPageProxy) and restores it only with the page's
//! session state. A traversable's shed ends with its tab
//! (standard.initTraversableStorageShed).
//!
//! THREADS: localStorage is [Exposed=Window]: an area is loaded, changed,
//! and its commits collected on its Browser's window thread only, and its
//! commit timer runs on that thread's loop. The WRITE runs on the Browser's
//! storage sequence (sequence.zig; lane prof2), as Chrome's StorageAreaImpl
//! collects its batch (CollectCommit) and hands it to its database's
//! sequence (AsyncDomStorageDatabase -> DomStorageDatabase::Commit): the
//! commit job owns copies of the batch's keys and values, and the window
//! thread never waits on disk. The commit's result is judged on the
//! sequence (LocalStorageImpl::OnCommitResult's error count is the
//! sequence's alone), and a recovery past the error threshold is posted
//! back to the window thread, which owns the areas. An area's first read
//! (`load`) waits for the writes posted before it (`barrier`): Chrome's
//! renderer blocks on the same read - its first localStorage access is a
//! synchronous GetAll (CachedStorageArea::EnsureLoaded), answered once the
//! storage service has loaded the area on its database sequence, after the
//! commits queued there.

const std = @import("std");
const invariant = @import("invariant");
const platform = @import("platform");
const sequence_mod = @import("sequence.zig");
const StorageSequence = sequence_mod.StorageSequence;

const log = std.log.scoped(.profile_storage);

/// The store localStorage keeps its items in.
pub const local_storage_store = "local_storage";

/// local_storage_impl.cc kCommitDefaultDelaySecs.
pub const commit_default_delay_ms: u64 = 5 * std.time.ms_per_s;
/// local_storage_impl.cc kMaxCommitsPerHour.
pub const max_commits_per_hour: usize = 60;
/// dom_storage_constants.h kCommitErrorThreshold.
pub const commit_error_threshold: u32 = 8;
const hour_ms: i64 = std.time.ms_per_hour;

/// How the Browser's storage arms a commit on its event loop: the loop's
/// timers (runtime.TimerInterface.setTimeoutOwned), which this module
/// cannot name - runtime imports storage. src/browser/profile_stores.zig
/// makes one from the Browser's EventLoop.
pub const CommitTimer = struct {
    context: *anyopaque,
    /// The window thread only: run `run(data)` after `ms`, on the Browser's
    /// window thread, or `drop(data)` if the loop ends first. 0: nothing
    /// was armed (the caller still owns `data`).
    arm: *const fn (context: *anyopaque, ms: u64, run: *const fn (?*anyopaque) void, data: ?*anyopaque, drop: *const fn (?*anyopaque) void) u64,
    /// The window thread only: cancel `id`; true only when it will never
    /// run.
    cancel: *const fn (context: *anyopaque, id: u64) bool,
    /// Any thread of the Browser (a worker's fetch stores cookies): run
    /// `run(data)` on the window thread `ms` after the loop takes the post,
    /// or `drop(data)` - on any thread - if it never will. Takes `data`
    /// whatever happens; it cannot be cancelled.
    post: *const fn (context: *anyopaque, ms: u64, run: *const fn (?*anyopaque) void, data: ?*anyopaque, drop: *const fn (?*anyopaque) void) void,
};

/// A lock a commit takes on a thread that is not the writers' own
/// (`Profile.guard`).
pub const Guard = struct {
    context: *anyopaque,
    lock: *const fn (context: *anyopaque) void,
    unlock: *const fn (context: *anyopaque) void,
};

/// StorageAreaImpl::RateLimiter: the time `samples` need at `rate` per
/// `quantum`, against the time elapsed. Chrome keeps the rate and the
/// samples as floats; so does this.
pub const RateLimiter = struct {
    rate: f32,
    samples: f32 = 0,
    quantum_ms: i64,

    pub fn init(desired_rate: usize, quantum_ms: i64) RateLimiter {
        // RateLimiter::RateLimiter: DCHECK_GT(desired_rate, 0ul).
        invariant.assert(desired_rate > 0, @src());
        return .{ .rate = @floatFromInt(desired_rate), .quantum_ms = quantum_ms };
    }

    pub fn addSamples(self: *RateLimiter, samples: usize) void {
        self.samples += @floatFromInt(samples);
    }

    /// ComputeTimeNeeded: time_quantum_ * (samples_ / rate_).
    pub fn timeNeededMs(self: RateLimiter) i64 {
        const needed = @as(f64, @floatFromInt(self.quantum_ms)) * @as(f64, self.samples / self.rate);
        return @intFromFloat(@min(needed, @as(f64, @floatFromInt(std.math.maxInt(i64) / 2))));
    }

    /// ComputeDelayNeeded: what is still needed after `elapsed_ms`, or 0.
    pub fn delayNeededMs(self: RateLimiter, elapsed_ms: i64) i64 {
        const needed = self.timeNeededMs();
        return if (needed > elapsed_ms) needed - elapsed_ms else 0;
    }
};

/// StorageAreaImpl::CommitBatch, keys and values mode: the keys changed
/// since the last commit, whose values the commit reads from the map.
const CommitBatch = struct {
    clear_all_first: bool = false,
    /// Every item of the map is written (after `clear_all_first`): a key
    /// that could not be recorded for lack of memory widens the batch to
    /// the whole area, so a change is never lost to the store. Crane's; a
    /// std::set insertion in Chrome cannot fail but by aborting.
    write_all: bool = false,
    /// OWNED keys.
    changed_keys: std.StringHashMapUnmanaged(void) = .empty,

    fn forgetKeys(self: *CommitBatch, allocator: std.mem.Allocator) void {
        var keys = self.changed_keys.keyIterator();
        while (keys.next()) |key| allocator.free(key.*);
        self.changed_keys.clearRetainingCapacity();
    }

    fn deinit(self: *CommitBatch, allocator: std.mem.Allocator) void {
        self.forgetKeys(allocator);
        self.changed_keys.deinit(allocator);
    }
};

/// One local storage area's link to the profile's store: a storage key's
/// localStorage bottle (Chrome's StorageAreaImpl for one StorageKey).
/// Owned by its Profile, which outlives the area's bottle and every timer
/// armed for it (the Browser's loop ends before its storage does).
pub const Area = struct {
    profile: *Profile,
    /// The area's records' key prefix: StorageKey.serialize ++ 0x00. OWNED.
    prefix: []u8,
    /// The bottle's map while the bottle lives; null once it has gone.
    map: ?*std.StringHashMap([]u8),
    /// StorageAreaImpl::start_time_.
    start_ms: i64,
    commit_rate: RateLimiter,
    data_rate: RateLimiter,
    batch: ?CommitBatch = null,
    /// The armed commit (0: none).
    timer_id: u64 = 0,

    /// The upper bound of the area's records, open: the prefix with its
    /// last byte, 0x00, raised to 0x01. OWNED.
    fn upperBound(self: *const Area) std.mem.Allocator.Error![]u8 {
        return std.mem.concat(self.profile.allocator, u8, &.{ self.prefix[0 .. self.prefix.len - 1], &.{0x01} });
    }

    /// A change of `key` is about to be made to the map: record it.
    pub fn recordKey(self: *Area, key: []const u8) void {
        const batch = self.batchIfNeeded();
        if (batch.write_all or batch.changed_keys.contains(key)) return;
        const allocator = self.profile.allocator;
        const owned = allocator.dupe(u8, key) catch return writeAllInstead(batch, allocator);
        batch.changed_keys.put(allocator, owned, {}) catch {
            allocator.free(owned);
            writeAllInstead(batch, allocator);
        };
    }

    /// The map is about to be cleared (StorageAreaImpl::DeleteAll).
    pub fn recordClear(self: *Area) void {
        const batch = self.batchIfNeeded();
        batch.clear_all_first = true;
        batch.write_all = false;
        batch.forgetKeys(self.profile.allocator);
    }

    fn writeAllInstead(batch: *CommitBatch, allocator: std.mem.Allocator) void {
        batch.clear_all_first = true;
        batch.write_all = true;
        batch.forgetKeys(allocator);
    }

    /// StorageAreaImpl::CreateCommitBatchIfNeeded: a new batch arms its
    /// commit.
    fn batchIfNeeded(self: *Area) *CommitBatch {
        if (self.batch == null) {
            self.batch = .{};
            self.startCommitTimer();
        }
        return &self.batch.?;
    }

    /// StorageAreaImpl::ComputeCommitDelay.
    pub fn commitDelayMs(self: *const Area) u64 {
        const elapsed = platform.monotonicMillis() - self.start_ms;
        const limited = @max(self.commit_rate.delayNeededMs(elapsed), self.data_rate.delayNeededMs(elapsed));
        return @max(commit_default_delay_ms, @as(u64, @intCast(limited)));
    }

    /// StorageAreaImpl::StartCommitTimer. With no timer to arm on (a
    /// Browser whose loop has none), the batch waits for the next flush.
    fn startCommitTimer(self: *Area) void {
        if (self.batch == null or self.timer_id != 0) return;
        const timer = self.profile.timer orelse return;
        self.timer_id = timer.arm(timer.context, self.commitDelayMs(), commitTimerFired, self, commitTimerDropped);
    }

    fn commitTimerFired(data: ?*anyopaque) void {
        const self: *Area = @ptrCast(@alignCast(data orelse return));
        // On a Profile's thread: under the shared maps' lock (`guard`).
        const guard = self.profile.guard;
        if (guard) |g| g.lock(g.context);
        defer if (guard) |g| g.unlock(g.context);
        self.timer_id = 0;
        self.commitChanges();
    }

    /// The loop ended with the commit armed: Browser.deinit flushed first,
    /// so nothing is left to write.
    fn commitTimerDropped(data: ?*anyopaque) void {
        const self: *Area = @ptrCast(@alignCast(data orelse return));
        const guard = self.profile.guard;
        if (guard) |g| g.lock(g.context);
        defer if (guard) |g| g.unlock(g.context);
        self.timer_id = 0;
    }

    /// StorageAreaImpl::CommitChanges and CollectCommit: the batch's
    /// changes, read from the map now and copied into a commit job, which
    /// the storage sequence writes in one write transaction; its result is
    /// the Profile's to judge there (OnCommitComplete -> DidCommit).
    pub fn commitChanges(self: *Area) void {
        var batch = self.batch orelse return;
        self.batch = null;
        defer batch.deinit(self.profile.allocator);
        // Its bottle has gone: nothing is left to write.
        const map = self.map orelse return;
        const job = self.collect(map, &batch) catch {
            // Not even the copies fit: nothing was handed over, and the
            // next commit writes the area whole, so no change is lost to the
            // store (Crane's; Chrome's CollectCommit cannot fail).
            writeAllInstead(self.batchIfNeeded(), self.profile.allocator);
            return;
        };
        self.commit_rate.addSamples(1);
        self.data_rate.addSamples(job.data_size);
        self.profile.sequence.post(&job.job);
    }

    /// CollectCommit: the batch as the records to write - each changed key's
    /// value from the map, or its deletion - copied. OWNED by the job.
    fn collect(self: *Area, map: *std.StringHashMap([]u8), batch: *const CommitBatch) std.mem.Allocator.Error!*CommitJob {
        const allocator = self.profile.allocator;
        const job = try allocator.create(CommitJob);
        job.* = .{ .profile = self.profile };
        errdefer job.destroy();
        if (batch.clear_all_first) {
            job.clear_lower = try allocator.dupe(u8, self.prefix);
            job.clear_upper = try self.upperBound();
        }
        if (batch.write_all) {
            try job.changes.ensureTotalCapacity(allocator, map.count());
            var items = map.iterator();
            while (items.next()) |item| try job.add(self.prefix, item.key_ptr.*, item.value_ptr.*);
            return job;
        }
        try job.changes.ensureTotalCapacity(allocator, batch.changed_keys.count());
        var keys = batch.changed_keys.keyIterator();
        while (keys.next()) |key| try job.add(self.prefix, key.*, map.get(key.*));
        return job;
    }

    /// Commit at once whatever is pending (ScheduleImmediateCommit).
    pub fn commitNow(self: *Area) void {
        if (self.timer_id != 0) {
            const timer = self.profile.timer.?;
            // A timer that may still run finds no batch.
            if (timer.cancel(timer.context, self.timer_id)) self.timer_id = 0;
        }
        self.commitChanges();
    }

    /// The bottle is going (its shelf's end): the area keeps nothing of it.
    /// Never a commit here - a bottle ends at its Browser's end, after the
    /// flush and after the platform state.
    pub fn detachMap(self: *Area) void {
        self.map = null;
        if (self.batch) |*batch| batch.deinit(self.profile.allocator);
        self.batch = null;
    }

    fn destroy(self: *Area) void {
        if (self.batch) |*batch| batch.deinit(self.profile.allocator);
        self.profile.allocator.free(self.prefix);
        self.profile.allocator.destroy(self);
    }
};

/// One commit of an area, collected on the window thread and written on the
/// storage sequence (DomStorageDatabase::Commit's batch). OWNED: every key
/// and value is a copy, so the area goes on changing meanwhile.
const CommitJob = struct {
    job: sequence_mod.Job = .{ .run = run, .drop = drop, .store = .local_storage },
    /// BORROWED: the Profile outlives the sequence's run of every job (the
    /// Browser's end stops the sequence before its storage ends).
    profile: *Profile,
    /// clear_all_first: every record in [clear_lower, clear_upper) deleted
    /// before the changes. Null when the batch did not clear.
    clear_lower: ?[]u8 = null,
    clear_upper: ?[]u8 = null,
    /// Record keys with their new values, or null: the record deleted.
    changes: std.ArrayListUnmanaged(Change) = .empty,
    /// The bytes the commit writes (keys and values), for the data rate.
    data_size: usize = 0,

    const Change = struct { key: []u8, value: ?[]u8 };

    /// The record of `key` under `prefix`: its value, or its deletion.
    /// Capacity reserved by the caller.
    fn add(self: *CommitJob, prefix: []const u8, key: []const u8, value: ?[]const u8) std.mem.Allocator.Error!void {
        const allocator = self.profile.allocator;
        const record_key = try std.mem.concat(allocator, u8, &.{ prefix, key });
        errdefer allocator.free(record_key);
        const owned_value: ?[]u8 = if (value) |bytes| try allocator.dupe(u8, bytes) else null;
        self.changes.appendAssumeCapacity(.{ .key = record_key, .value = owned_value });
        self.data_size += key.len + if (value) |bytes| bytes.len else 0;
    }

    fn destroy(self: *CommitJob) void {
        const allocator = self.profile.allocator;
        for (self.changes.items) |change| {
            allocator.free(change.key);
            if (change.value) |value| allocator.free(value);
        }
        self.changes.deinit(allocator);
        if (self.clear_lower) |bytes| allocator.free(bytes);
        if (self.clear_upper) |bytes| allocator.free(bytes);
        allocator.destroy(self);
    }

    /// On the storage sequence: the write, and its result judged.
    fn run(job: *sequence_mod.Job) void {
        const self: *CommitJob = @fieldParentPtr("job", job);
        const profile = self.profile;
        const result = self.write();
        self.destroy();
        profile.onCommitResult(result);
    }

    /// The sequence had stopped: the Browser is ending and its flush ran
    /// before, so this commit came too late to be written.
    fn drop(job: *sequence_mod.Job) void {
        const self: *CommitJob = @fieldParentPtr("job", job);
        log.warn("a localStorage commit came after the Browser's storage sequence stopped; it is not written", .{});
        self.destroy();
    }

    fn write(self: *CommitJob) platform.StoreError!void {
        const store = try platform.openStore(self.profile.browser, platform.Str.from(local_storage_store), .{});
        defer platform.closeStore(store);
        const transaction = try platform.beginTransaction(store, .write);
        self.writeAll(transaction) catch |err| {
            platform.abortTransaction(transaction);
            return err;
        };
        // Ends the transaction, committed or not.
        return platform.commitTransaction(transaction);
    }

    fn writeAll(self: *CommitJob, transaction: *platform.StoreTransaction) platform.StoreError!void {
        if (self.clear_lower) |lower| try platform.storeDeleteRange(transaction, .{
            .lower = platform.Bytes.from(lower),
            .has_lower = true,
            .upper = platform.Bytes.from(self.clear_upper.?),
            .has_upper = true,
            .upper_open = true,
        });
        for (self.changes.items) |change| {
            const key = platform.Bytes.from(change.key);
            if (change.value) |value| {
                try platform.storePut(transaction, key, platform.Bytes.from(value));
            } else try platform.storeDelete(transaction, key);
        }
    }
};

/// LocalStorageImpl::DeleteAndRecreateDatabase's deletion, on the storage
/// sequence: after every commit posted before it, before every commit
/// posted after.
const DeleteJob = struct {
    job: sequence_mod.Job = .{ .run = run, .drop = drop, .store = .local_storage },
    profile: *Profile,

    fn run(job: *sequence_mod.Job) void {
        const self: *DeleteJob = @fieldParentPtr("job", job);
        const profile = self.profile;
        profile.allocator.destroy(self);
        platform.deleteStore(profile.browser, platform.Str.from(local_storage_store)) catch |err| switch (err) {
            error.NotFound => {},
            else => log.err("deleting the profile's localStorage store failed: {s}", .{@errorName(err)}),
        };
    }

    fn drop(job: *sequence_mod.Job) void {
        const self: *DeleteJob = @fieldParentPtr("job", job);
        self.profile.allocator.destroy(self);
    }
};

/// The Browser's profile, for its local storage: the BrowserPlatform whose
/// stores are under the directory, the timers commits arm on, and every
/// area read from it.
pub const Profile = struct {
    allocator: std.mem.Allocator,
    /// BORROWED: the Browser's platform state, which outlives every commit
    /// (Browser.deinit flushes before it ends it).
    browser: *platform.BrowserPlatform,
    timer: ?CommitTimer,
    /// BORROWED: the Browser's storage sequence, which writes every commit
    /// and stops before this ends (profile_stores.flush).
    sequence: *StorageSequence,
    /// The lock every localStorage map of a shared storage is read and
    /// written under (storage.UserAgentStorage `shared`, lane conc1 B3): a
    /// commit timer that fires on a Profile's thread (lane conc1 B5c-1)
    /// takes it, as the window thread's writers do. Null: the window
    /// thread's own storage, its timers on that thread.
    guard: ?Guard = null,
    /// The window thread's.
    areas: std.ArrayListUnmanaged(*Area) = .empty,
    /// LocalStorageImpl::commit_error_count_: the storage sequence's alone
    /// (each commit's result is judged where it was written).
    commit_error_count: u32 = 0,
    /// LocalStorageImpl::tried_to_recover_from_commit_errors_: the
    /// sequence's.
    tried_to_recover: bool = false,

    /// `allocator` must be thread-safe: commit jobs are freed on the
    /// storage sequence.
    pub fn create(allocator: std.mem.Allocator, browser: *platform.BrowserPlatform, timer: ?CommitTimer, sequence: *StorageSequence) std.mem.Allocator.Error!*Profile {
        const self = try allocator.create(Profile);
        self.* = .{ .allocator = allocator, .browser = browser, .timer = timer, .sequence = sequence };
        return self;
    }

    /// With the Browser's storage, after its loop ended (no timer is armed)
    /// and after its platform state ended: nothing here touches a store.
    pub fn destroy(self: *Profile) void {
        for (self.areas.items) |area| area.destroy();
        self.areas.deinit(self.allocator);
        self.allocator.destroy(self);
    }

    /// The area of `serialized_key` (a storage key's serialization) for the
    /// bottle map `map`, its items read from the store into the map, which
    /// is empty. Null when the read failed (StorageAreaImpl::OnMapLoaded's
    /// failure): the area is then the Browser's in memory alone, and logged.
    pub fn load(self: *Profile, serialized_key: []const u8, map: *std.StringHashMap([]u8), quota: u64) std.mem.Allocator.Error!?*Area {
        const prefix = try std.mem.concat(self.allocator, u8, &.{ serialized_key, &.{0x00} });
        errdefer self.allocator.free(prefix);
        try self.areas.ensureUnusedCapacity(self.allocator, 1);
        const area = try self.allocator.create(Area);
        errdefer self.allocator.destroy(area);
        area.* = .{
            .profile = self,
            .prefix = prefix,
            .map = map,
            .start_ms = platform.monotonicMillis(),
            .commit_rate = .init(max_commits_per_hour, hour_ms),
            .data_rate = .init(@intCast(quota), hour_ms),
        };
        // The localStorage writes posted before this read are written first
        // (the area may have had a bottle before, its last batch still on
        // the sequence): Chrome's first read of an area waits for them too,
        // on DOM storage's own database sequence - and for no other store's
        // work (sequence_mod.Store). Under load Cache Storage's start-up
        // purge held a first read here for 11.6-13.2 s (queue 195).
        self.sequence.barrierFor(.local_storage);
        self.readInto(area, map) catch |err| {
            clearMap(map);
            if (err == error.OutOfMemory) return error.OutOfMemory;
            log.err("localStorage of {s} could not be read from the profile ({s}): it is kept in memory for this Browser only, as Chrome's StorageAreaImpl::OnMapLoaded detaches an area it cannot read", .{ serialized_key, @errorName(err) });
            self.allocator.free(prefix);
            self.allocator.destroy(area);
            return null;
        };
        self.areas.appendAssumeCapacity(area);
        return area;
    }

    fn clearMap(map: *std.StringHashMap([]u8)) void {
        var items = map.iterator();
        while (items.next()) |item| {
            map.allocator.free(item.key_ptr.*);
            map.allocator.free(item.value_ptr.*);
        }
        map.clearRetainingCapacity();
    }

    fn readInto(self: *Profile, area: *const Area, map: *std.StringHashMap([]u8)) platform.StoreError!void {
        const upper = try area.upperBound();
        defer self.allocator.free(upper);
        // A profile with no localStorage store holds no items: the area
        // reads as empty and nothing is made here; its first commit makes
        // the store, on the storage sequence (CommitJob.write). Firefox and
        // Safari do this. Gecko's PrepareDatastoreOp::DatabaseWork answers a
        // missing database with an empty datastore (DatabaseNotAvailable),
        // and Connection::EnsureStorageConnection makes it at the first
        // flush (dom/localstorage/ActorsParent.cpp, mozilla-firefox/firefox
        // 3e9b55ee9bf8). WebKit's SQLiteStorageArea reads through
        // prepareDatabase(ShouldCreateIfNotExists::No) and makes the file at
        // setItem (Source/WebKit/NetworkProcess/storage/SQLiteStorageArea.cpp,
        // WebKit 427aea7bf7fd). Chrome makes it at the first connection
        // instead: LocalStorageImpl::BindStorageArea -> RunWhenConnected ->
        // InitiateConnection -> AsyncDomStorageDatabase::Open, whose
        // sqlite::OpenDatabase creates a brand-new database's tables
        // (components/services/storage/dom_storage/local_storage_impl.cc and
        // sqlite/sqlite_database_utils.cc, chromium/src 42a796ac7ca3), on its
        // database sequence while the renderer's first access waits. No page
        // can tell the two apart; Crane follows the two browsers. Making the
        // store here - a file, its WAL and its table, each synced, on the
        // window's thread - took 3.8-38.5 s under write load, and a C API
        // evaluation that touched localStorage first passed its 30 s (lane
        // flakes9, queue 195).
        const store = platform.openStore(self.browser, platform.Str.from(local_storage_store), .{ .create = false }) catch |err| switch (err) {
            error.NotFound => return,
            else => return err,
        };
        defer platform.closeStore(store);
        const transaction = try platform.beginTransaction(store, .read);
        // A read transaction commits nothing: its end.
        defer platform.abortTransaction(transaction);
        const cursor = try platform.openCursor(transaction, .{
            .lower = platform.Bytes.from(area.prefix),
            .has_lower = true,
            .upper = platform.Bytes.from(upper),
            .has_upper = true,
            .upper_open = true,
        }, .forward);
        defer platform.closeCursor(cursor);
        // The map's own allocator owns its keys and values.
        const map_allocator = map.allocator;
        while (try platform.cursorNext(cursor, map_allocator)) |record| {
            const record_key = record.key.slice();
            defer map_allocator.free(record_key);
            const value = record.value.slice();
            errdefer map_allocator.free(value);
            const key = try map_allocator.dupe(u8, record_key[area.prefix.len..]);
            errdefer map_allocator.free(key);
            try map.putNoClobber(key, @constCast(value));
        }
    }

    /// LocalStorageImpl::ShutDown and Flush: every area's pending batch,
    /// handed to the storage sequence now (ScheduleImmediateCommit).
    /// Browser.deinit's, before the sequence stops (profile_stores.flush:
    /// the stop writes what was handed over) and before its loop and its
    /// platform state end.
    pub fn flush(self: *Profile) void {
        for (self.areas.items) |area| area.commitNow();
    }

    /// LocalStorageImpl::OnCommitResult, on the storage sequence: the
    /// count is the sequence's; a recovery is the window thread's, posted
    /// there.
    fn onCommitResult(self: *Profile, result: platform.StoreError!void) void {
        if (result) |_| {
            self.commit_error_count = 0;
            return;
        } else |err| {
            log.warn("a localStorage commit to the profile failed: {s} (consecutive failures: {d})", .{ @errorName(err), self.commit_error_count + 1 });
            self.commit_error_count += 1;
            if (self.commit_error_count <= commit_error_threshold) return;
            // "there isn't really anything left to try, so" the errors
            // are ignored.
            if (self.tried_to_recover) return;
            self.tried_to_recover = true;
            self.commit_error_count = 0;
            // With no loop to post to (a Browser whose loop has no timers)
            // the areas cannot be told: the errors go on being counted.
            const timer = self.timer orelse return;
            timer.post(timer.context, 0, recoverPosted, self, ignoreRecovery);
        }
    }

    fn recoverPosted(data: ?*anyopaque) void {
        const self: *Profile = @ptrCast(@alignCast(data orelse return));
        const guard = self.guard;
        if (guard) |g| g.lock(g.context);
        defer if (guard) |g| g.unlock(g.context);
        self.deleteAndRecreate();
    }

    /// The loop ended first: the Browser is ending, nothing to recover.
    fn ignoreRecovery(data: ?*anyopaque) void {
        _ = data;
    }

    /// LocalStorageImpl::DeleteAndRecreateDatabase (kCommitErrorThreshold
    /// exceeded), on the window thread: the store's deletion goes to the
    /// sequence, after the commits already there, and every live area is
    /// written to it whole, from its map, by commits posted after it (see
    /// the file's comment for how this differs from Chrome's dropped areas).
    fn deleteAndRecreate(self: *Profile) void {
        log.err("more than {d} consecutive localStorage commits failed: the profile's store is deleted and made again", .{commit_error_threshold});
        if (self.allocator.create(DeleteJob)) |job| {
            job.* = .{ .profile = self };
            self.sequence.post(&job.job);
        } else |_| log.err("the profile's localStorage store could not be deleted: out of memory", .{});
        for (self.areas.items) |area| {
            if (area.map == null) continue;
            const batch = area.batchIfNeeded();
            Area.writeAllInstead(batch, self.allocator);
        }
    }
};

test "RateLimiter: the time samples need at their rate, less what has elapsed" {
    var commits = RateLimiter.init(max_commits_per_hour, hour_ms);
    try std.testing.expectEqual(@as(i64, 0), commits.delayNeededMs(0));
    // One commit needs a minute of the hour.
    commits.addSamples(1);
    try std.testing.expectEqual(@as(i64, std.time.ms_per_min), commits.timeNeededMs());
    try std.testing.expectEqual(@as(i64, std.time.ms_per_min - 1000), commits.delayNeededMs(1000));
    try std.testing.expectEqual(@as(i64, 0), commits.delayNeededMs(2 * std.time.ms_per_min));
    // A whole quota written needs the whole hour.
    var bytes = RateLimiter.init(1024, hour_ms);
    bytes.addSamples(1024);
    try std.testing.expectEqual(hour_ms, bytes.timeNeededMs());
}

fn ignoreEvent(context: ?*anyopaque, event: *const platform.PlatformEvent) callconv(.c) void {
    _ = .{ context, event };
}

const no_events: platform.EventSink = .{ .context = null, .post = ignoreEvent };

test "localStorage areas read from and flush to a profile directory; a store is touched only with a profile" {
    const testing = std.testing;
    const standard = @import("standard.zig");
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    const base = try tmp.dir.realPathFileAlloc(testing.io, ".", testing.allocator);
    defer testing.allocator.free(base);
    const directory = try std.fs.path.join(testing.allocator, &.{ base, "profile" });
    defer testing.allocator.free(directory);
    const key = standard.StorageKey.initBorrowed("https://example.test", "https://example.test", false);
    const other = standard.StorageKey.initBorrowed("https://other.test", "https://other.test", false);
    {
        const browser = try platform.createBrowserPlatform(testing.allocator, &.{ .profile_dir = platform.Str.from(directory) }, no_events);
        defer platform.destroyBrowserPlatform(browser);
        var user_agent_storage = standard.UserAgentStorage.init(testing.allocator);
        defer user_agent_storage.deinit();
        // Stopped first (the defers run in reverse), as at a Browser's end:
        // what was handed to it is written before the storage and the
        // platform state end.
        var sequence = StorageSequence.init(testing.allocator);
        defer sequence.deinit();
        try sequence.start();
        // No timer: every batch waits for the flush.
        try user_agent_storage.attachProfile(browser, null, &sequence);
        const map = (try standard.obtainLocalStorageBottleMap(&user_agent_storage, key, .localStorage)).?;
        try map.set("a", "1");
        try map.set("b", "2");
        try map.set("b", "3");
        try testing.expect(map.delete("a"));
        try map.set("gone", "x");
        _ = map.delete("gone");
        const area = map.area.?;
        try testing.expect(area.batch != null);
        const elsewhere = (try standard.obtainLocalStorageBottleMap(&user_agent_storage, other, .localStorage)).?;
        try elsewhere.set("b", "other");
        user_agent_storage.flushProfile();
        try testing.expect(area.batch == null);
        // A cleared area, then one item: committed as one batch.
        elsewhere.clear();
        try elsewhere.set("c", "4");
        user_agent_storage.flushProfile();
    }
    const browser = try platform.createBrowserPlatform(testing.allocator, &.{ .profile_dir = platform.Str.from(directory) }, no_events);
    defer platform.destroyBrowserPlatform(browser);
    var user_agent_storage = standard.UserAgentStorage.init(testing.allocator);
    defer user_agent_storage.deinit();
    var sequence = StorageSequence.init(testing.allocator);
    defer sequence.deinit();
    try sequence.start();
    try user_agent_storage.attachProfile(browser, null, &sequence);
    const map = (try standard.obtainLocalStorageBottleMap(&user_agent_storage, key, .localStorage)).?;
    try testing.expectEqual(@as(usize, 1), map.count());
    try testing.expectEqualStrings("3", map.get("b").?);
    const elsewhere = (try standard.obtainLocalStorageBottleMap(&user_agent_storage, other, .localStorage)).?;
    try testing.expectEqual(@as(usize, 1), elsewhere.count());
    try testing.expectEqualStrings("4", elsewhere.get("c").?);

    // Without a profile, nothing records: the map is all there is.
    var in_memory = standard.UserAgentStorage.init(testing.allocator);
    defer in_memory.deinit();
    const memory_map = (try standard.obtainLocalStorageBottleMap(&in_memory, key, .localStorage)).?;
    try memory_map.set("k", "v");
    try testing.expect(memory_map.area == null);
    try testing.expect(in_memory.profile == null);
}

/// A job that holds the storage sequence until its gate is set: what is
/// handed over behind it waits.
const Held = struct {
    job: sequence_mod.Job = .{ .run = run, .drop = drop },
    gate: sequence_mod.Done = .{},

    fn run(job: *sequence_mod.Job) void {
        const self: *Held = @fieldParentPtr("job", job);
        self.gate.wait();
    }

    fn drop(job: *sequence_mod.Job) void {
        _ = job;
    }
};

/// The records of the profile's localStorage store, read on this thread.
fn countRecords(browser: *platform.BrowserPlatform) !usize {
    const store = try platform.openStore(browser, platform.Str.from(local_storage_store), .{});
    defer platform.closeStore(store);
    const transaction = try platform.beginTransaction(store, .read);
    defer platform.abortTransaction(transaction);
    const cursor = try platform.openCursor(transaction, .all, .forward);
    defer platform.closeCursor(cursor);
    var records: usize = 0;
    while (try platform.cursorNext(cursor, std.testing.allocator)) |record| {
        std.testing.allocator.free(record.key.slice());
        std.testing.allocator.free(record.value.slice());
        records += 1;
    }
    return records;
}

test "a localStorage commit is written on the storage sequence: the window thread hands it over and goes on" {
    const testing = std.testing;
    const standard = @import("standard.zig");
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    const base = try tmp.dir.realPathFileAlloc(testing.io, ".", testing.allocator);
    defer testing.allocator.free(base);
    const directory = try std.fs.path.join(testing.allocator, &.{ base, "profile" });
    defer testing.allocator.free(directory);
    const key = standard.StorageKey.initBorrowed("https://example.test", "https://example.test", false);
    const browser = try platform.createBrowserPlatform(testing.allocator, &.{ .profile_dir = platform.Str.from(directory) }, no_events);
    defer platform.destroyBrowserPlatform(browser);
    var user_agent_storage = standard.UserAgentStorage.init(testing.allocator);
    defer user_agent_storage.deinit();
    var sequence = StorageSequence.init(testing.allocator);
    defer sequence.deinit();
    try sequence.start();
    try user_agent_storage.attachProfile(browser, null, &sequence);
    const map = (try standard.obtainLocalStorageBottleMap(&user_agent_storage, key, .localStorage)).?;
    // The sequence is held: what is handed to it waits behind.
    var held: Held = .{};
    sequence.post(&held.job);
    try map.set("a", "1");
    try map.set("b", "2");
    user_agent_storage.flushProfile();
    // Handed over, and the area goes on: its batch is gone, nothing is in
    // the store yet, and a change made now is a batch of its own.
    try testing.expect(map.area.?.batch == null);
    try testing.expectEqual(@as(usize, 0), try countRecords(browser));
    try map.set("c", "3");
    try testing.expectEqual(@as(usize, 0), try countRecords(browser));
    held.gate.set();
    sequence.barrier();
    // The first commit, as collected: "c" was not in it.
    try testing.expectEqual(@as(usize, 2), try countRecords(browser));
    user_agent_storage.flushProfile();
    sequence.barrier();
    try testing.expectEqual(@as(usize, 3), try countRecords(browser));
}

/// An area's first read (`Profile.load`, through the bottle map), on a thread
/// of its own, so a test can hold the storage sequence while it waits.
const FirstRead = struct {
    user_agent_storage: *@import("standard.zig").UserAgentStorage,
    key: @import("standard.zig").StorageKey,
    done: sequence_mod.Done = .{},
    value: ?[]u8 = null,
    failure: ?anyerror = null,

    fn run(self: *FirstRead) void {
        defer self.done.set();
        const standard = @import("standard.zig");
        const map = (standard.obtainLocalStorageBottleMap(self.user_agent_storage, self.key, .localStorage) catch |err| {
            self.failure = err;
            return;
        }) orelse {
            self.failure = error.NoMap;
            return;
        };
        if (map.get("kept")) |value| self.value = std.testing.allocator.dupe(u8, value) catch null;
    }

    /// Whether the read returned within `guard_ms` of real time - a guard
    /// only: a read that waits for nothing returns at once.
    fn returnedWithin(self: *const FirstRead, guard_ms: i64) bool {
        const until = platform.monotonicMillis() + guard_ms;
        while (!self.done.isSet()) {
            if (platform.monotonicMillis() > until) return false;
            platform.sleepThread(std.time.ns_per_ms);
        }
        return true;
    }
};

test "an area's first read waits for no other store's job on the storage sequence" {
    // Chrome loads a localStorage area on DOM storage's own database sequence
    // (AsyncDomStorageDatabase), and Cache Storage's operations on their own
    // scheduler: an area's load never waits for a Cache Storage write. Here
    // another store's job - Cache Storage's start-up purge, say - holds the
    // Browser's one sequence, and the first read of an area must not wait
    // for it (lane flakes9, queue 195: it waited 11.6 and 13.2 s for that
    // purge under load, and its evaluation passed the C API's 30 s).
    const testing = std.testing;
    const standard = @import("standard.zig");
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    const base = try tmp.dir.realPathFileAlloc(testing.io, ".", testing.allocator);
    defer testing.allocator.free(base);
    const directory = try std.fs.path.join(testing.allocator, &.{ base, "profile" });
    defer testing.allocator.free(directory);
    const browser = try platform.createBrowserPlatform(testing.allocator, &.{ .profile_dir = platform.Str.from(directory) }, no_events);
    defer platform.destroyBrowserPlatform(browser);
    var user_agent_storage = standard.UserAgentStorage.init(testing.allocator);
    defer user_agent_storage.deinit();
    var sequence = StorageSequence.init(testing.allocator);
    defer sequence.deinit();
    try sequence.start();
    try user_agent_storage.attachProfile(browser, null, &sequence);
    // The read below makes no file: a first read on a profile with no
    // localStorage store finds the area empty (readInto). Making the store
    // - a file, its WAL and its table, each synced - took 19-21 s under
    // write load, and a 10 s bound on the read failed in a gate on that
    // alone (queue 256).
    // Another store's job holds the sequence (Held is no localStorage job).
    var held: Held = .{};
    sequence.post(&held.job);
    // Released before the sequence ends, whatever the outcome.
    defer held.gate.set();
    var read: FirstRead = .{ .user_agent_storage = &user_agent_storage, .key = standard.StorageKey.initBorrowed("https://example.test", "https://example.test", false) };
    const thread = try std.Thread.spawn(.{}, FirstRead.run, .{&read});
    // It returns while the other store's job is still held. Real time is
    // only the guard against a hang: a read that waited for the held job
    // would wait for its gate, which opens only after this.
    const returned = read.returnedWithin(120_000);
    held.gate.set();
    thread.join();
    try testing.expect(returned);
    if (read.failure) |err| return err;
}

test "an area's first read still waits for the localStorage writes posted before it, and sees them" {
    // The order the first read keeps (StorageAreaImpl's load after the
    // area's own pending commit): a commit handed to the sequence before
    // another reader's first read of the same area is written first, and
    // read back. A second UserAgentStorage on the same profile and sequence
    // stands for a reader that never saw the first's map.
    const testing = std.testing;
    const standard = @import("standard.zig");
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    const base = try tmp.dir.realPathFileAlloc(testing.io, ".", testing.allocator);
    defer testing.allocator.free(base);
    const directory = try std.fs.path.join(testing.allocator, &.{ base, "profile" });
    defer testing.allocator.free(directory);
    const key = standard.StorageKey.initBorrowed("https://example.test", "https://example.test", false);
    const browser = try platform.createBrowserPlatform(testing.allocator, &.{ .profile_dir = platform.Str.from(directory) }, no_events);
    defer platform.destroyBrowserPlatform(browser);
    var writer_storage = standard.UserAgentStorage.init(testing.allocator);
    defer writer_storage.deinit();
    var reader_storage = standard.UserAgentStorage.init(testing.allocator);
    defer reader_storage.deinit();
    var sequence = StorageSequence.init(testing.allocator);
    defer sequence.deinit();
    try sequence.start();
    try writer_storage.attachProfile(browser, null, &sequence);
    try reader_storage.attachProfile(browser, null, &sequence);
    // The writer's area is read before the sequence is held.
    const map = (try standard.obtainLocalStorageBottleMap(&writer_storage, key, .localStorage)).?;
    // The sequence is held, and the writer's commit waits behind it.
    var held: Held = .{};
    sequence.post(&held.job);
    defer held.gate.set();
    try map.set("kept", "written first");
    writer_storage.flushProfile();
    var read: FirstRead = .{ .user_agent_storage = &reader_storage, .key = key };
    defer if (read.value) |value| testing.allocator.free(value);
    const thread = try std.Thread.spawn(.{}, FirstRead.run, .{&read});
    // The read waits for the commit, which waits for the held job.
    const early = read.returnedWithin(200);
    held.gate.set();
    thread.join();
    try testing.expect(!early);
    if (read.failure) |err| return err;
    try testing.expectEqualStrings("written first", read.value orelse return error.NotRead);
}

test "a fresh profile's first localStorage read makes no store; the area's first commit makes it" {
    // A profile with no localStorage store holds no items: the first read
    // finds the area empty and makes nothing, as Firefox and Safari read a
    // missing database (see readInto). Making the store inside the read - a
    // file, its WAL and its table, each synced, on the window's thread -
    // took 3.8-38.5 s under write load, and a C API evaluation that touched
    // localStorage first passed its 30 s (lane flakes9, queue 195).
    const testing = std.testing;
    const standard = @import("standard.zig");
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    const base = try tmp.dir.realPathFileAlloc(testing.io, ".", testing.allocator);
    defer testing.allocator.free(base);
    const directory = try std.fs.path.join(testing.allocator, &.{ base, "profile" });
    defer testing.allocator.free(directory);
    const key = standard.StorageKey.initBorrowed("https://example.test", "https://example.test", false);
    const browser = try platform.createBrowserPlatform(testing.allocator, &.{ .profile_dir = platform.Str.from(directory) }, no_events);
    defer platform.destroyBrowserPlatform(browser);
    var user_agent_storage = standard.UserAgentStorage.init(testing.allocator);
    defer user_agent_storage.deinit();
    var sequence = StorageSequence.init(testing.allocator);
    defer sequence.deinit();
    try sequence.start();
    try user_agent_storage.attachProfile(browser, null, &sequence);
    const map = (try standard.obtainLocalStorageBottleMap(&user_agent_storage, key, .localStorage)).?;
    // Read, empty, and still the profile's: its writes go to the store.
    try testing.expectEqual(@as(usize, 0), map.count());
    try testing.expect(map.area != null);
    try testing.expectError(error.NotFound, platform.openStore(browser, platform.Str.from(local_storage_store), .{ .create = false }));
    // The first commit, on the storage sequence, makes the store.
    try map.set("kept", "written");
    user_agent_storage.flushProfile();
    sequence.barrier();
    const store = try platform.openStore(browser, platform.Str.from(local_storage_store), .{ .create = false });
    platform.closeStore(store);
    try testing.expectEqual(@as(usize, 1), try countRecords(browser));
}

test "the commit delay: Chrome's 5 s default, longer once the commit rate limit needs it" {
    var area: Area = .{
        .profile = undefined,
        .prefix = &.{},
        .map = null,
        .start_ms = platform.monotonicMillis(),
        .commit_rate = .init(max_commits_per_hour, hour_ms),
        .data_rate = .init(5 * 1024 * 1024, hour_ms),
    };
    try std.testing.expectEqual(commit_default_delay_ms, area.commitDelayMs());
    // Thirty commits at once need half an hour: the next waits for it.
    area.commit_rate.addSamples(30);
    try std.testing.expect(area.commitDelayMs() > 29 * std.time.ms_per_min);
}
