//! A shared worker client that HTML suspends - every Document of its owner
//! set is in the back/forward cache, and its extended lifetime, if any, has
//! run out (GitHub #632, lane bfw2, [ruling bfw2-2]) - as the registry sees
//! it: kept from its suspension to its resumption (setEnvironmentCached on
//! the shared worker's own environment, which its loop reports), the root
//! its dedicated workers are kept with (#626's mechanism, its root the
//! Window OR shared worker at the top of the owner chain), so neither it nor
//! they use their registration while kept; claim() claims it and evicts
//! nothing; and a registration broadcast that can change nothing in it (it
//! made no ServiceWorkerContainer) is not posted to it while it is kept.
//!
//! Driven without threads or an engine: a recording Effects stands in for
//! the owner, as in bfw1_cached_worker_clients_test.zig.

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
/// the window that registered it, outside the scope; `shared`, a shared
/// worker in it (https://example.com/app/s.js), and `dedicated`, a dedicated
/// worker `shared` made (https://example.com/app/w.js) - both controlled by
/// v1 when `controlled`. The log is empty.
const Fixture = struct {
    page: *reg.Environment,
    shared: *reg.Environment,
    dedicated: *reg.Environment,
    v1: u64,

    fn make(recorder: *Recorder, registry: *Registry, controlled: bool) !Fixture {
        const page = try addEnvironment(registry, .window, origin ++ "/page.html", null);
        const shared = try addEnvironment(registry, .shared_worker, origin ++ "/app/s.js", null);
        const dedicated = try addEnvironment(registry, .dedicated_worker, origin ++ "/app/w.js", shared);
        const v1 = try installAndActivate(recorder, registry, page, origin ++ "/sw.js", "v1", 1);
        if (controlled) {
            registry.setActiveWorker(shared, registry.findWorker(v1).?);
            registry.setActiveWorker(dedicated, registry.findWorker(v1).?);
        }
        recorder.dropLog();
        return .{ .page = page, .shared = shared, .dedicated = dedicated, .v1 = v1 };
    }

    fn registration(registry: *Registry) *reg.Registration {
        return registry.getRegistration(origin, origin ++ "/app/").?;
    }
};

test "bfw2: a kept shared worker's dedicated workers, nested ones too, are kept with it and shown again with it; a window's are not" {
    var recorder: Recorder = .{ .allocator = testing.allocator };
    defer recorder.deinit();
    var registry = Registry.init(testing.allocator, recorder.effects(), 71);
    defer registry.deinit();
    const shared = try addEnvironment(&registry, .shared_worker, origin ++ "/s.js", null);
    const worker = try addEnvironment(&registry, .dedicated_worker, origin ++ "/w.js", shared);
    const nested = try addEnvironment(&registry, .dedicated_worker, origin ++ "/nested.js", worker);
    const window = try addEnvironment(&registry, .window, origin ++ "/top.html", null);
    const windows_worker = try addEnvironment(&registry, .dedicated_worker, origin ++ "/w.js", window);

    registry.setEnvironmentCached(shared, true);
    try testing.expect(shared.cached);
    try testing.expect(worker.cached);
    try testing.expect(nested.cached);
    try testing.expect(!window.cached);
    try testing.expect(!windows_worker.cached);

    registry.setEnvironmentCached(shared, false);
    try testing.expect(!shared.cached);
    try testing.expect(!worker.cached);
    try testing.expect(!nested.cached);
}

test "bfw2: a dedicated worker made while the shared worker that made it is kept starts kept" {
    var recorder: Recorder = .{ .allocator = testing.allocator };
    defer recorder.deinit();
    var registry = Registry.init(testing.allocator, recorder.effects(), 72);
    defer registry.deinit();
    const shared = try addEnvironment(&registry, .shared_worker, origin ++ "/s.js", null);
    const running = try addEnvironment(&registry, .shared_worker, origin ++ "/r.js", null);
    registry.setEnvironmentCached(shared, true);

    const worker = try addEnvironment(&registry, .dedicated_worker, origin ++ "/w.js", shared);
    registry.inheritCached(worker);
    try testing.expect(worker.cached);
    const running_worker = try addEnvironment(&registry, .dedicated_worker, origin ++ "/w.js", running);
    registry.inheritCached(running_worker);
    try testing.expect(!running_worker.cached);

    registry.setEnvironmentCached(shared, false);
    try testing.expect(!worker.cached);
}

test "bfw2: a kept shared worker and its dedicated worker keep no newer version waiting: both get the new one and hear controllerchange, and nothing evicts" {
    var recorder: Recorder = .{ .allocator = testing.allocator };
    defer recorder.deinit();
    var registry = Registry.init(testing.allocator, recorder.effects(), 73);
    defer registry.deinit();
    const fixture = try Fixture.make(&recorder, &registry, true);
    registry.setEnvironmentCached(fixture.shared, true);

    const v2 = try installAndActivate(&recorder, &registry, fixture.page, origin ++ "/sw2.js", "v2", 2);
    const registration = Fixture.registration(&registry);
    if (registration.active == null or registration.active.?.id != v2) recorder.dump();
    try testing.expectEqual(v2, registration.active.?.id);
    try testing.expect(!recorder.evictedAny());
    var buffer: [48]u8 = undefined;
    for ([_]*reg.Environment{ fixture.shared, fixture.dedicated }) |environment| {
        try testing.expectEqual(v2, environment.active_worker.?.id);
        try testing.expect(recorder.told(environment, try std.fmt.bufPrint(&buffer, "controllerchange {d} activating", .{v2})));
    }
}

test "bfw2: claim() reaching a kept shared worker claims it, and evicts nothing" {
    var recorder: Recorder = .{ .allocator = testing.allocator };
    defer recorder.deinit();
    var registry = Registry.init(testing.allocator, recorder.effects(), 74);
    defer registry.deinit();
    const fixture = try Fixture.make(&recorder, &registry, false);
    registry.setEnvironmentCached(fixture.shared, true);

    try registry.claim(fixture.v1);
    if (recorder.evictedAny()) recorder.dump();
    try testing.expect(!recorder.evictedAny());
    try testing.expectEqual(fixture.v1, fixture.shared.active_worker.?.id);
    var buffer: [48]u8 = undefined;
    try testing.expect(recorder.told(fixture.shared, try std.fmt.bufPrint(&buffer, "controllerchange {d} activated", .{fixture.v1})));
}

test "bfw2: unregistering while a kept shared worker and its dedicated worker are controlled clears the registration at once; shown again, neither has a controller and both hear controllerchange" {
    var recorder: Recorder = .{ .allocator = testing.allocator };
    defer recorder.deinit();
    var registry = Registry.init(testing.allocator, recorder.effects(), 75);
    defer registry.deinit();
    const fixture = try Fixture.make(&recorder, &registry, true);
    registry.setEnvironmentCached(fixture.shared, true);

    try registry.scheduleJob(try registry.createJob(.{
        .job_type = .unregister,
        .storage_key = origin,
        .scope_url = origin ++ "/app/",
        .client = .{ .environment = fixture.page.id, .promise = 2 },
        .referrer = fixture.page.creation_url,
    }));
    try testing.expect((try recorder.runQueuedJobs(&registry)) == null);
    var buffer: [48]u8 = undefined;
    const redundant = try std.fmt.bufPrint(&buffer, "worker {d} redundant", .{fixture.v1});
    if (!recorder.told(fixture.shared, redundant)) recorder.dump();
    try testing.expect(recorder.told(fixture.shared, redundant));
    try testing.expect(!recorder.evictedAny());
    recorder.dropLog();

    registry.setEnvironmentCached(fixture.shared, false);
    for ([_]*reg.Environment{ fixture.shared, fixture.dedicated }) |environment| {
        try testing.expect(environment.active_worker == null);
        try testing.expect(recorder.told(environment, "controllerchange 0 none"));
    }
}

test "bfw2: a kept shared worker with no ServiceWorkerContainer hears no registration broadcast but its controller's state" {
    var recorder: Recorder = .{ .allocator = testing.allocator };
    defer recorder.deinit();
    var registry = Registry.init(testing.allocator, recorder.effects(), 76);
    defer registry.deinit();
    const fixture = try Fixture.make(&recorder, &registry, true);
    registry.setEnvironmentCached(fixture.shared, true);

    const v2 = try installAndActivate(&recorder, &registry, fixture.page, origin ++ "/sw2.js", "v2", 2);
    var buffer: [48]u8 = undefined;
    if (recorder.told(fixture.shared, " = ")) recorder.dump();
    try testing.expect(!recorder.told(fixture.shared, " = "));
    try testing.expect(!recorder.told(fixture.shared, "updatefound"));
    try testing.expect(!recorder.told(fixture.shared, try std.fmt.bufPrint(&buffer, "worker {d} installing", .{v2})));
    try testing.expect(recorder.told(fixture.shared, try std.fmt.bufPrint(&buffer, "worker {d} redundant", .{fixture.v1})));

    // Shown again: every broadcast again.
    registry.setEnvironmentCached(fixture.shared, false);
    recorder.dropLog();
    _ = try installAndActivate(&recorder, &registry, fixture.page, origin ++ "/sw3.js", "v3", 3);
    try testing.expect(recorder.told(fixture.shared, "installing = "));
}

test "bfw2: a shared worker that is not kept - an owner is shown, or it is in its extended lifetime - still uses its registration: a newer version waits" {
    var recorder: Recorder = .{ .allocator = testing.allocator };
    defer recorder.deinit();
    var registry = Registry.init(testing.allocator, recorder.effects(), 77);
    defer registry.deinit();
    const fixture = try Fixture.make(&recorder, &registry, true);
    _ = try installAndActivate(&recorder, &registry, fixture.page, origin ++ "/sw2.js", "v2", 2);
    const registration = Fixture.registration(&registry);
    try testing.expectEqual(fixture.v1, registration.active.?.id);
    try testing.expect(registration.waiting != null);
    try testing.expect(!fixture.shared.cached);
    try testing.expect(!fixture.dedicated.cached);
}
