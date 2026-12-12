//! A platform Reply whose caller does not wait for it (GH #396).
//!
//! The platform protocol lets a Reply complete from any thread, at any time,
//! after the Browser's end included (docs/platform-protocol.md section 4: "a
//! pending request's record outlives its Browser until the platform completes
//! it") - an embedder's native dialog the user closes later, a position fix
//! that arrives after the page went. A caller that waits for its Reply
//! (a futex, a pause until the answer) needs nothing more. One that does not
//! hands the platform a `Link` as the Reply's context:
//!
//! - the link lives in the Browser's HOST allocator (the embedder's, which
//!   made the Browser and outlives it - the protocol's contract), never in the
//!   Browser's heap;
//! - it holds its owner - the Browser-side state that takes the answer -
//!   weakly: the owner's end `detach`es it (`Outstanding.detachAll`), and a
//!   completion after that only frees;
//! - it runs once and counts two references, the Reply's and the owner's;
//!   the last one frees it.
//!
//! Chromium's shape for its JavaScript dialogs (content/browser/web_contents/
//! web_contents_impl.cc, RunJavaScriptDialog): the close callback is bound to
//! the WebContents' weak pointer inside CloseDialogCallbackWrapper, a
//! RefCountedThreadSafe run-once wrapper; reproduced here, not copied.
const std = @import("std");
const platform = @import("platform");

const Allocator = std.mem.Allocator;

fn lock(mutex: *std.Io.Mutex) void {
    std.Io.Threaded.mutexLockUncancelable(mutex);
}

fn unlock(mutex: *std.Io.Mutex) void {
    std.Io.Threaded.mutexUnlock(mutex);
}

/// The link of a Reply whose value is a `T`, carrying the owner's `Data`.
pub fn Link(comptime T: type, comptime Data: type) type {
    return struct {
        const Self = @This();

        /// What a completion does while the owner lives: with the link's
        /// lock held, so the owner cannot end meanwhile. `value` is null for
        /// a drop, and BORROWED for the call. On the platform's thread. It
        /// takes what `data` holds of the Browser's, and returns whether it
        /// took the link off its owner's list (`Outstanding.remove`): then the
        /// owner's reference goes here; otherwise the owner's end, which has
        /// the link already, detaches it.
        pub const Complete = *const fn (owner: *anyopaque, link: *Self, value: ?*const T) bool;
        /// What the owner's end lets go of in `data` - what it holds of the
        /// Browser's - when no completion took it. On the owner's thread.
        pub const LetGo = *const fn (data: *Data) void;

        host_allocator: Allocator,
        mutex: std.Io.Mutex = .init,
        /// The Reply's and the owner's.
        refs: std.atomic.Value(u32) = .init(2),
        /// The owner, until it ends (`detach`).
        owner: ?*anyopaque,
        data: Data,
        complete: Complete,
        let_go: ?LetGo,
        /// The platform completed it (once).
        completed: bool = false,

        pub fn create(host_allocator: Allocator, owner: *anyopaque, data: Data, complete: Complete, let_go: ?LetGo) Allocator.Error!*Self {
            const self = try host_allocator.create(Self);
            self.* = .{ .host_allocator = host_allocator, .owner = owner, .data = data, .complete = complete, .let_go = let_go };
            return self;
        }

        /// The Reply to hand the platform: it owns the Reply's reference.
        pub fn reply(self: *Self) platform.Reply(T) {
            return .{ .context = self, .deliver = &deliver, .drop = &drop };
        }

        fn deliver(context: *anyopaque, value: *const T) callconv(.c) void {
            const self: *Self = @ptrCast(@alignCast(context));
            self.finish(value);
        }

        fn drop(context: *anyopaque) callconv(.c) void {
            const self: *Self = @ptrCast(@alignCast(context));
            self.finish(null);
        }

        fn finish(self: *Self, value: ?*const T) void {
            var owner_let_go = false;
            lock(&self.mutex);
            if (!self.completed) {
                self.completed = true;
                if (self.owner) |owner| {
                    if (self.complete(owner, self, value)) {
                        self.owner = null;
                        owner_let_go = true;
                    }
                }
            }
            unlock(&self.mutex);
            if (owner_let_go) self.unref();
            self.unref();
        }

        /// Whether the platform has completed it. Any thread.
        pub fn isCompleted(self: *Self) bool {
            lock(&self.mutex);
            defer unlock(&self.mutex);
            return self.completed;
        }

        /// The owner ends, or stops waiting: a completion from now on only
        /// frees, and what `data` holds of the Browser's goes now (`let_go`)
        /// unless a completion took it. Drops the owner's reference. On the
        /// owner's thread.
        pub fn detach(self: *Self) void {
            lock(&self.mutex);
            self.owner = null;
            if (!self.completed) if (self.let_go) |let_go| {
                let_go(&self.data);
                self.let_go = null;
            };
            unlock(&self.mutex);
            self.unref();
        }

        fn unref(self: *Self) void {
            if (self.refs.fetchSub(1, .acq_rel) != 1) return;
            self.host_allocator.destroy(self);
        }
    };
}

/// An owner's outstanding links: added as a Reply is handed out, removed by
/// its completion (`remove`, from `Complete`), the rest detached at the
/// owner's end (`detachAll`). Its own lock: a completion runs on the
/// platform's thread, under its link's lock - the order is always a link's
/// lock, then this one; `detachAll` takes a link's only after letting this go.
pub fn Outstanding(comptime L: type) type {
    return struct {
        const Self = @This();

        mutex: std.Io.Mutex = .init,
        links: std.ArrayListUnmanaged(*L) = .empty,

        pub fn add(self: *Self, allocator: Allocator, link: *L) Allocator.Error!void {
            lock(&self.mutex);
            defer unlock(&self.mutex);
            try self.links.append(allocator, link);
        }

        /// `link` completed: it leaves the list - true - and its completion
        /// drops the owner's reference; false when `detachAll` has it already.
        pub fn remove(self: *Self, link: *L) bool {
            lock(&self.mutex);
            defer unlock(&self.mutex);
            for (self.links.items, 0..) |item, i| {
                if (item == link) {
                    _ = self.links.swapRemove(i);
                    return true;
                }
            }
            return false;
        }

        /// `map` of the first listed link it answers for, under this list's
        /// lock - a listed link cannot be freed meanwhile (its completion
        /// takes it off first). `map` reads the link's `data` only: it must
        /// not take the link's lock (the order is a link's lock, then this).
        pub fn findMap(self: *Self, context: anytype, comptime R: type, comptime map: fn (@TypeOf(context), *L) ?R) ?R {
            lock(&self.mutex);
            defer unlock(&self.mutex);
            for (self.links.items) |item| if (map(context, item)) |found| return found;
            return null;
        }

        /// The owner's end: every link still listed is detached.
        pub fn detachAll(self: *Self, allocator: Allocator) void {
            lock(&self.mutex);
            var taken = self.links;
            self.links = .empty;
            unlock(&self.mutex);
            defer taken.deinit(allocator);
            for (taken.items) |link| link.detach();
        }
    };
}
