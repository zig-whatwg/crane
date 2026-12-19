//! A dedicated worker client whose page the back/forward cache keeps
//! (GitHub #626, lane bfw1, [ruling bfw1-1]), as the registry sees it: kept
//! with the Window at the top of its owner chain and shown again with it, so
//! it is not using its registration while kept, as the Window is not
//! (Registry.setEnvironmentCached); nothing evicts its page - what reaches
//! it waits in its suspended event loop; and a registration broadcast that
//! can change nothing in it (it made no ServiceWorkerContainer, so it holds
//! no service worker object) is not posted to it while it is kept.
//!
//! Driven without threads or an engine: a recording Effects stands in for
//! the owner, as in registry_test.zig.

const std = @import("std");
const testing = std.testing;
const sw = @import("service_worker");
const reg = sw.registry;
const Registry = reg.Registry;

/// What the algorithms asked of their owner, in order.
const Recorder = struct {
    allocator: std.mem.Allocator,
    log: std.ArrayListUnmanaged([]u8) = .empty,
    run_jobs: std.ArrayListUnmanaged([]u8) = .empty,
    started: std.ArrayListUnmanaged(u64) = .empty,
    lifecycle: std.ArrayListUnmanaged(u64) = .empty,

    fn deinit(self: *Recorder) void {
        self.dropLog();
        self.log.deinit(self.allocator);
        for (self.run_jobs.items) |s| self.allocator.free(s);
        self.run_jobs.deinit(self.allocator);
        self.started.deinit(self.allocator);
        self.lifecycle.deinit(self.allocator);
    }

    fn dropLog(self: *Recorder) void {
        for (self.log.items) |line| self.allocator.free(line);
        self.log.clearRetainingCapacity();
    }

    fn effects(self: *Recorder) reg.Effects {
        return .{
            .ctx = self,
            .notify = notify,
            .queue_run_job = queueRunJob,
            .start_worker = startWorker,
            .terminate_worker = nothingForWorker,
            .dispatch_lifecycle = dispatchLifecycle,
            .start_answered = startAnswered,
            .free_fetch_client = freeNothing,
            .free_policy = freeNothing,
            .now_ms = nowMs,
            .idle = nothingForWorker,
        };
    }

    fn of(ctx: *anyopaque) *Recorder {
        return @ptrCast(@alignCast(ctx));
    }

    fn notify(ctx: *anyopaque, environment: *reg.Environment, message: reg.Message) void {
        const self = of(ctx);
        const line = switch (message) {
            .worker_state => |m| std.fmt.allocPrint(self.allocator, "{d}: worker {d} {s}", .{ environment.id, m.worker, @tagName(m.state) }),
            .registration_slot => |m| std.fmt.allocPrint(self.allocator, "{d}: {s} = {d}", .{ environment.id, @tagName(m.slot), if (m.worker) |w| w.id else 0 }),
            .update_found => std.fmt.allocPrint(self.allocator, "{d}: updatefound", .{environment.id}),
            .update_via_cache => |m| std.fmt.allocPrint(self.allocator, "{d}: registration {d} update via cache {s}", .{ environment.id, m.registration, @tagName(m.mode) }),
            .controller_change => |m| std.fmt.allocPrint(self.allocator, "{d}: controllerchange {d} {s}", .{ environment.id, if (m) |w| w.id else 0, if (m) |w| @tagName(w.state) else "none" }),
            .cached_eviction => |cause| std.fmt.allocPrint(self.allocator, "{d}: evict {s}", .{ environment.id, @tagName(cause) }),
            .ready => std.fmt.allocPrint(self.allocator, "{d}: ready", .{environment.id}),
            else => std.fmt.allocPrint(self.allocator, "{d}: {s}", .{ environment.id, @tagName(message) }),
        } catch return;
        self.log.append(self.allocator, line) catch self.allocator.free(line);
    }

    fn queueRunJob(ctx: *anyopaque, scope_url: []const u8) void {
        const self = of(ctx);
        const copy = self.allocator.dupe(u8, scope_url) catch return;
        self.run_jobs.append(self.allocator, copy) catch self.allocator.free(copy);
    }

    fn startWorker(ctx: *anyopaque, worker: *reg.Worker, _: bool) void {
        of(ctx).started.append(of(ctx).allocator, worker.id) catch {};
    }

    fn dispatchLifecycle(ctx: *anyopaque, _: *reg.Worker, _: reg.LifecycleEvent, op: u64) void {
        of(ctx).lifecycle.append(of(ctx).allocator, op) catch {};
    }

    fn startAnswered(_: *anyopaque, _: *reg.Worker, _: u64, _: bool) void {}
    fn nothingForWorker(_: *anyopaque, _: *reg.Worker) void {}
    fn freeNothing(_: *anyopaque, _: *anyopaque) void {}

    fn nowMs(_: *anyopaque) i64 {
        return 1_000_000;
    }

    /// Run the queued Run Job tasks, in order; return the fetch the last one
    /// asked for (the caller owns it).
    fn runQueuedJobs(self: *Recorder, registry: *Registry) !?reg.FetchPlan {
        var plan: ?reg.FetchPlan = null;
        while (self.run_jobs.items.len > 0) {
            const scope_url = self.run_jobs.orderedRemove(0);
            defer self.allocator.free(scope_url);
            if (plan) |*p| p.deinit(self.allocator);
            plan = try registry.runJob(scope_url);
        }
        return plan;
    }

    /// Whether some line of the log starts with "<environment>: " and
    /// contains `text`.
    fn told(self: *const Recorder, environment: *const reg.Environment, text: []const u8) bool {
        var buffer: [24]u8 = undefined;
        const prefix = std.fmt.bufPrint(&buffer, "{d}: ", .{environment.id}) catch return false;
        for (self.log.items) |line| {
            if (std.mem.startsWith(u8, line, prefix) and std.mem.indexOf(u8, line, text) != null) return true;
        }
        return false;
    }

    fn evictedAny(self: *const Recorder) bool {
        for (self.log.items) |line| if (std.mem.indexOf(u8, line, ": evict ") != null) return true;
        return false;
    }

    fn dump(self: *const Recorder) void {
        std.debug.print("log:\n", .{});
        for (self.log.items) |line| std.debug.print("  {s}\n", .{line});
    }
};

var endpoint_dummy: u8 = 0;

const origin = "https://example.com";

fn addEnvironment(registry: *Registry, kind: reg.EnvironmentKind, url: []const u8, owner: ?*const reg.Environment) !*reg.Environment {
    return registry.addEnvironment(.{
        .kind = kind,
        .origin = origin,
        .creation_url = url,
        .owner = if (owner) |o| o.id else 0,
        .endpoint = &endpoint_dummy,
    });
}

/// Register, install and activate `script` for https://example.com/app/,
/// from `client`: the new worker's id.
fn installAndActivate(recorder: *Recorder, registry: *Registry, client: *reg.Environment, script: []const u8, body: []const u8, promise: u64) !u64 {
    try registry.scheduleJob(try registry.createJob(.{
        .job_type = .register,
        .storage_key = origin,
        .scope_url = origin ++ "/app/",
        .script_url = script,
        .client = .{ .environment = client.id, .promise = promise },
        .referrer = client.creation_url,
    }));
    var plan = (try recorder.runQueuedJobs(registry)).?;
    defer plan.deinit(testing.allocator);
    var outcome: reg.FetchOutcome = .{ .has_updated_resources = true, .checked_network = true };
    try outcome.resources.append(testing.allocator, .{
        .url = try testing.allocator.dupe(u8, plan.script_url),
        .body = try testing.allocator.dupe(u8, body),
        .content_type = try testing.allocator.dupe(u8, "text/javascript"),
    });
    try registry.updateFetched(plan.job, &outcome);
    const worker_id = recorder.started.items[recorder.started.items.len - 1];
    try registry.workerEvaluated(worker_id, true, true);
    // The install event; the activate event, if it activated.
    while (recorder.lifecycle.items.len > 0) try registry.lifecycleEventDone(recorder.lifecycle.orderedRemove(0), false);
    return worker_id;
}

/// A registration for https://example.com/app/ with `v1` active; `page`,
/// the window that registered it, outside the scope; `top`, another window
/// outside it, whose dedicated worker `worker` (https://example.com/app/w.js)
/// is in it - controlled by v1 when `controlled`. The log is empty.
const Fixture = struct {
    page: *reg.Environment,
    top: *reg.Environment,
    worker: *reg.Environment,
    v1: u64,

    fn make(recorder: *Recorder, registry: *Registry, controlled: bool) !Fixture {
        const page = try addEnvironment(registry, .window, origin ++ "/page.html", null);
        const top = try addEnvironment(registry, .window, origin ++ "/top.html", null);
        const worker = try addEnvironment(registry, .dedicated_worker, origin ++ "/app/w.js", top);
        const v1 = try installAndActivate(recorder, registry, page, origin ++ "/sw.js", "v1", 1);
        if (controlled) registry.setActiveWorker(worker, registry.findWorker(v1).?);
        recorder.dropLog();
        return .{ .page = page, .top = top, .worker = worker, .v1 = v1 };
    }

    fn registration(registry: *Registry) *reg.Registration {
        return registry.getRegistration(origin, origin ++ "/app/").?;
    }
};

test "bfw1: a page's dedicated workers, nested ones too, are kept with its window and shown again with it; another page's are not" {
    var recorder: Recorder = .{ .allocator = testing.allocator };
    defer recorder.deinit();
    var registry = Registry.init(testing.allocator, recorder.effects(), 61);
    defer registry.deinit();
    const top = try addEnvironment(&registry, .window, origin ++ "/top.html", null);
    const worker = try addEnvironment(&registry, .dedicated_worker, origin ++ "/w.js", top);
    const nested = try addEnvironment(&registry, .dedicated_worker, origin ++ "/nested.js", worker);
    const other = try addEnvironment(&registry, .window, origin ++ "/other.html", null);
    const others_worker = try addEnvironment(&registry, .dedicated_worker, origin ++ "/w.js", other);

    registry.setEnvironmentCached(top, true);
    try testing.expect(top.cached);
    try testing.expect(worker.cached);
    try testing.expect(nested.cached);
    try testing.expect(!other.cached);
    try testing.expect(!others_worker.cached);

    registry.setEnvironmentCached(top, false);
    try testing.expect(!top.cached);
    try testing.expect(!worker.cached);
    try testing.expect(!nested.cached);
}

test "bfw1: a dedicated worker made while its page is kept starts kept; one of a page that is shown does not" {
    var recorder: Recorder = .{ .allocator = testing.allocator };
    defer recorder.deinit();
    var registry = Registry.init(testing.allocator, recorder.effects(), 62);
    defer registry.deinit();
    const top = try addEnvironment(&registry, .window, origin ++ "/top.html", null);
    const shown = try addEnvironment(&registry, .window, origin ++ "/shown.html", null);
    registry.setEnvironmentCached(top, true);

    const worker = try addEnvironment(&registry, .dedicated_worker, origin ++ "/w.js", top);
    registry.inheritCached(worker);
    try testing.expect(worker.cached);
    const nested = try addEnvironment(&registry, .dedicated_worker, origin ++ "/nested.js", worker);
    registry.inheritCached(nested);
    try testing.expect(nested.cached);
    const shown_worker = try addEnvironment(&registry, .dedicated_worker, origin ++ "/w.js", shown);
    registry.inheritCached(shown_worker);
    try testing.expect(!shown_worker.cached);

    // Shown again with its window.
    registry.setEnvironmentCached(top, false);
    try testing.expect(!worker.cached);
    try testing.expect(!nested.cached);
}

test "bfw1: claim() reaching a kept page's worker claims it, and evicts nothing" {
    var recorder: Recorder = .{ .allocator = testing.allocator };
    defer recorder.deinit();
    var registry = Registry.init(testing.allocator, recorder.effects(), 63);
    defer registry.deinit();
    const fixture = try Fixture.make(&recorder, &registry, false);
    registry.setEnvironmentCached(fixture.top, true);
    try testing.expect(fixture.worker.cached);

    try registry.claim(fixture.v1);
    if (recorder.evictedAny()) recorder.dump();
    try testing.expect(!recorder.evictedAny());
    // Claimed as a shown worker would be: controlled, and its
    // controllerchange waits in its suspended event loop.
    try testing.expectEqual(fixture.v1, fixture.worker.active_worker.?.id);
    var buffer: [48]u8 = undefined;
    try testing.expect(recorder.told(fixture.worker, try std.fmt.bufPrint(&buffer, "controllerchange {d} activated", .{fixture.v1})));
}

test "bfw1: a kept page's worker keeps no newer version waiting: it gets the new one, hears controllerchange, and nothing evicts" {
    var recorder: Recorder = .{ .allocator = testing.allocator };
    defer recorder.deinit();
    var registry = Registry.init(testing.allocator, recorder.effects(), 64);
    defer registry.deinit();
    const fixture = try Fixture.make(&recorder, &registry, true);
    registry.setEnvironmentCached(fixture.top, true);

    // No client uses the registration (page and top are outside it, the
    // worker is kept): the new version activates at once.
    const v2 = try installAndActivate(&recorder, &registry, fixture.page, origin ++ "/sw2.js", "v2", 2);
    const registration = Fixture.registration(&registry);
    if (registration.active == null or registration.active.?.id != v2) recorder.dump();
    try testing.expectEqual(v2, registration.active.?.id);
    try testing.expect(!recorder.evictedAny());
    // Activate step 8: the worker, using the registration, has the new
    // worker, and its controllerchange waits in its suspended loop.
    try testing.expectEqual(v2, fixture.worker.active_worker.?.id);
    var buffer: [48]u8 = undefined;
    try testing.expect(recorder.told(fixture.worker, try std.fmt.bufPrint(&buffer, "controllerchange {d} activating", .{v2})));
}

test "bfw1: unregistering while a kept page's worker is controlled clears the registration at once and evicts nothing; shown again, the worker has no controller and hears controllerchange" {
    var recorder: Recorder = .{ .allocator = testing.allocator };
    defer recorder.deinit();
    var registry = Registry.init(testing.allocator, recorder.effects(), 65);
    defer registry.deinit();
    const fixture = try Fixture.make(&recorder, &registry, true);
    registry.setEnvironmentCached(fixture.top, true);

    try registry.scheduleJob(try registry.createJob(.{
        .job_type = .unregister,
        .storage_key = origin,
        .scope_url = origin ++ "/app/",
        .client = .{ .environment = fixture.page.id, .promise = 2 },
        .referrer = fixture.page.creation_url,
    }));
    try testing.expect((try recorder.runQueuedJobs(&registry)) == null);
    // Cleared at once: v1 is redundant.
    var buffer: [48]u8 = undefined;
    if (!recorder.told(fixture.worker, try std.fmt.bufPrint(&buffer, "worker {d} redundant", .{fixture.v1}))) recorder.dump();
    try testing.expect(recorder.told(fixture.worker, try std.fmt.bufPrint(&buffer, "worker {d} redundant", .{fixture.v1})));
    try testing.expect(!recorder.evictedAny());
    recorder.dropLog();

    // Shown again: its controller went redundant while it was kept, so it
    // has none now and hears so.
    registry.setEnvironmentCached(fixture.top, false);
    try testing.expect(fixture.worker.active_worker == null);
    try testing.expect(recorder.told(fixture.worker, "controllerchange 0 none"));
}

test "bfw1: a kept worker with no ServiceWorkerContainer hears no registration broadcast but its controller's state; one with a container hears them all" {
    var recorder: Recorder = .{ .allocator = testing.allocator };
    defer recorder.deinit();
    var registry = Registry.init(testing.allocator, recorder.effects(), 66);
    defer registry.deinit();
    const fixture = try Fixture.make(&recorder, &registry, true);
    // A second worker of the same page that made a container.
    const with_container = try addEnvironment(&registry, .dedicated_worker, origin ++ "/app/w2.js", fixture.top);
    with_container.has_container = true;
    registry.setActiveWorker(with_container, registry.findWorker(fixture.v1).?);
    registry.setEnvironmentCached(fixture.top, true);

    const v2 = try installAndActivate(&recorder, &registry, fixture.page, origin ++ "/sw2.js", "v2", 2);
    var buffer: [48]u8 = undefined;
    // No container: no slot change, no updatefound, no state of a worker
    // that is not its controller - but its controller's going redundant,
    // and the new one's states once it is its controller.
    if (recorder.told(fixture.worker, " = ")) recorder.dump();
    try testing.expect(!recorder.told(fixture.worker, " = "));
    try testing.expect(!recorder.told(fixture.worker, "updatefound"));
    try testing.expect(!recorder.told(fixture.worker, try std.fmt.bufPrint(&buffer, "worker {d} installing", .{v2})));
    try testing.expect(recorder.told(fixture.worker, try std.fmt.bufPrint(&buffer, "worker {d} redundant", .{fixture.v1})));
    try testing.expect(recorder.told(fixture.worker, try std.fmt.bufPrint(&buffer, "worker {d} activated", .{v2})));
    // A container: all of them.
    try testing.expect(recorder.told(with_container, "installing = "));
    try testing.expect(recorder.told(with_container, "updatefound"));
    try testing.expect(recorder.told(with_container, try std.fmt.bufPrint(&buffer, "worker {d} installing", .{v2})));

    // Shown again, the worker hears every broadcast again.
    registry.setEnvironmentCached(fixture.top, false);
    recorder.dropLog();
    _ = try installAndActivate(&recorder, &registry, fixture.page, origin ++ "/sw3.js", "v3", 3);
    try testing.expect(recorder.told(fixture.worker, "installing = "));
}

test "bfw1: the worker of a page that is shown still uses its registration: a newer version waits" {
    var recorder: Recorder = .{ .allocator = testing.allocator };
    defer recorder.deinit();
    var registry = Registry.init(testing.allocator, recorder.effects(), 67);
    defer registry.deinit();
    const fixture = try Fixture.make(&recorder, &registry, true);
    _ = try installAndActivate(&recorder, &registry, fixture.page, origin ++ "/sw2.js", "v2", 2);
    const registration = Fixture.registration(&registry);
    try testing.expectEqual(fixture.v1, registration.active.?.id);
    try testing.expect(registration.waiting != null);
    try testing.expect(!fixture.worker.cached);
}
