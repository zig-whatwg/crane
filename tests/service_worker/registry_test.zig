//! The service worker registry's algorithms, driven without threads or an
//! engine: a recording Effects stands in for the owner, and the tests answer
//! what the algorithms wait for (the script fetch, the worker's start, the
//! lifecycle events) by calling the registry's resume steps.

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
    terminated: std.ArrayListUnmanaged(u64) = .empty,
    lifecycle: std.ArrayListUnmanaged(struct { worker: u64, event: reg.LifecycleEvent, op: u64 }) = .empty,
    idled: std.ArrayListUnmanaged(u64) = .empty,
    /// Each `other` waiter's answer: (worker, waiter, ok).
    answered: std.ArrayListUnmanaged(struct { worker: u64, waiter: u64, ok: bool }) = .empty,
    now: i64 = 1_000_000,

    fn deinit(self: *Recorder) void {
        for (self.log.items) |line| self.allocator.free(line);
        self.log.deinit(self.allocator);
        for (self.run_jobs.items) |s| self.allocator.free(s);
        self.run_jobs.deinit(self.allocator);
        self.started.deinit(self.allocator);
        self.terminated.deinit(self.allocator);
        self.lifecycle.deinit(self.allocator);
        self.idled.deinit(self.allocator);
        self.answered.deinit(self.allocator);
    }

    fn effects(self: *Recorder) reg.Effects {
        return .{
            .ctx = self,
            .notify = notify,
            .queue_run_job = queueRunJob,
            .start_worker = startWorker,
            .terminate_worker = terminateWorker,
            .dispatch_lifecycle = dispatchLifecycle,
            .start_answered = startAnswered,
            .free_fetch_client = freeNothing,
            .free_policy = freeNothing,
            .now_ms = nowMs,
            .idle = idle,
        };
    }

    fn of(ctx: *anyopaque) *Recorder {
        return @ptrCast(@alignCast(ctx));
    }

    fn notify(ctx: *anyopaque, environment: *reg.Environment, message: reg.Message) void {
        const self = of(ctx);
        const line = switch (message) {
            .resolve_registration => |m| std.fmt.allocPrint(self.allocator, "{d}: resolve registration {s}", .{ environment.id, m.registration.scope_url }),
            .resolve_boolean => |m| std.fmt.allocPrint(self.allocator, "{d}: resolve {}", .{ environment.id, m.value }),
            .resolve_undefined => std.fmt.allocPrint(self.allocator, "{d}: resolve undefined", .{environment.id}),
            .reject => |m| std.fmt.allocPrint(self.allocator, "{d}: reject {s}", .{ environment.id, @tagName(m.kind) }),
            .worker_state => |m| std.fmt.allocPrint(self.allocator, "{d}: worker {d} {s}", .{ environment.id, m.worker, @tagName(m.state) }),
            .registration_slot => |m| std.fmt.allocPrint(self.allocator, "{d}: {s} = {d}", .{ environment.id, @tagName(m.slot), if (m.worker) |w| w.id else 0 }),
            .update_found => std.fmt.allocPrint(self.allocator, "{d}: updatefound", .{environment.id}),
            // The new controller as Notify Controller Change saw it: the
            // realm makes its object from it before firing the event.
            .controller_change => |m| std.fmt.allocPrint(self.allocator, "{d}: controllerchange {d} {s}", .{ environment.id, if (m) |w| w.id else 0, if (m) |w| @tagName(w.state) else "none" }),
            .ready => |m| std.fmt.allocPrint(self.allocator, "{d}: ready {s}", .{ environment.id, m.scope_url }),
            .update_via_cache => |m| std.fmt.allocPrint(self.allocator, "{d}: registration {d} update via cache {s}", .{ environment.id, m.registration, @tagName(m.mode) }),
            .cached_eviction => |cause| std.fmt.allocPrint(self.allocator, "{d}: evict {s}", .{ environment.id, @tagName(cause) }),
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

    fn terminateWorker(ctx: *anyopaque, worker: *reg.Worker) void {
        of(ctx).terminated.append(of(ctx).allocator, worker.id) catch {};
    }

    fn dispatchLifecycle(ctx: *anyopaque, worker: *reg.Worker, event: reg.LifecycleEvent, op: u64) void {
        of(ctx).lifecycle.append(of(ctx).allocator, .{ .worker = worker.id, .event = event, .op = op }) catch {};
    }

    fn startAnswered(ctx: *anyopaque, worker: *reg.Worker, waiter: u64, ok: bool) void {
        of(ctx).answered.append(of(ctx).allocator, .{ .worker = worker.id, .waiter = waiter, .ok = ok }) catch {};
    }
    fn freeNothing(_: *anyopaque, _: *anyopaque) void {}

    fn nowMs(ctx: *anyopaque) i64 {
        return of(ctx).now;
    }

    fn idle(ctx: *anyopaque, worker: *reg.Worker) void {
        of(ctx).idled.append(of(ctx).allocator, worker.id) catch {};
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

    fn expectLog(self: *Recorder, expected: []const []const u8) !void {
        defer {
            for (self.log.items) |line| self.allocator.free(line);
            self.log.clearRetainingCapacity();
        }
        const same = self.log.items.len == expected.len and for (expected, self.log.items) |e, got| {
            if (!std.mem.eql(u8, e, got)) break false;
        } else true;
        if (!same) {
            std.debug.print("log:\n", .{});
            for (self.log.items) |line| std.debug.print("  {s}\n", .{line});
        }
        try testing.expectEqual(expected.len, self.log.items.len);
        for (expected, self.log.items) |e, got| try testing.expectEqualStrings(e, got);
    }
};

var endpoint_dummy: u8 = 0;

fn addWindow(registry: *Registry, url: []const u8) !*reg.Environment {
    return registry.addEnvironment(.{
        .kind = .window,
        .origin = "https://example.com",
        .creation_url = url,
        .endpoint = &endpoint_dummy,
    });
}

fn registerJob(registry: *Registry, client: *reg.Environment, script: []const u8, scope_url: []const u8, promise: u64) !void {
    const job = try registry.createJob(.{
        .job_type = .register,
        .storage_key = "https://example.com",
        .scope_url = scope_url,
        .script_url = script,
        .client = .{ .environment = client.id, .promise = promise },
        .referrer = client.creation_url,
    });
    try registry.scheduleJob(job);
}

/// The fetch answered: the main script, with `body`, changed or not.
fn answerFetch(registry: *Registry, plan: *reg.FetchPlan, body: []const u8, changed: bool) !void {
    defer plan.deinit(testing.allocator);
    var outcome: reg.FetchOutcome = .{ .has_updated_resources = changed, .checked_network = true };
    try outcome.resources.append(testing.allocator, .{
        .url = try testing.allocator.dupe(u8, plan.script_url),
        .body = try testing.allocator.dupe(u8, body),
        .content_type = try testing.allocator.dupe(u8, "text/javascript"),
    });
    try registry.updateFetched(plan.job, &outcome);
}

test "a registration runs Register, Update, Install and Activate, and each realm hears it in order" {
    var recorder: Recorder = .{ .allocator = testing.allocator };
    defer recorder.deinit();
    var registry = Registry.init(testing.allocator, recorder.effects(), 1);
    defer registry.deinit();

    const page = try addWindow(&registry, "https://example.com/page.html");
    try registerJob(&registry, page, "https://example.com/sw.js", "https://example.com/", 7);
    // Schedule Job step 5: the queue was empty - Run Job is queued.
    try testing.expectEqual(@as(usize, 1), recorder.run_jobs.items.len);

    var plan = (try recorder.runQueuedJobs(&registry)).?;
    try testing.expectEqualStrings("https://example.com/sw.js", plan.script_url);
    try testing.expect(plan.newest == null);
    // Fetch hook step 2: update via cache "imports" bypasses the HTTP cache.
    try testing.expect(plan.bypass_http_cache);
    try answerFetch(&registry, &plan, "self.oninstall = () => {};", true);

    // Update step 15: Run Service Worker.
    try testing.expectEqual(@as(usize, 1), recorder.started.items.len);
    const worker_id = recorder.started.items[0];
    try registry.workerEvaluated(worker_id, true, true);

    // Install steps 4-11: installing, its state, the job promise, updatefound,
    // then the install event.
    try recorder.expectLog(&.{
        "1: installing = 4",
        "1: worker 4 installing",
        "1: resolve registration https://example.com/",
        "1: updatefound",
    });
    try testing.expectEqual(@as(u64, 4), worker_id);
    try testing.expectEqual(@as(usize, 1), recorder.lifecycle.items.len);
    try testing.expectEqual(reg.LifecycleEvent.install, recorder.lifecycle.items[0].event);
    try registry.lifecycleEventDone(recorder.lifecycle.items[0].op, false);

    // Install 17-19 and Activate 3-7 (no client uses it: activated at once),
    // then the activate event.
    try recorder.expectLog(&.{
        "1: waiting = 4",
        "1: installing = 0",
        "1: worker 4 installed",
        "1: active = 4",
        "1: waiting = 0",
        "1: worker 4 activating",
        "1: ready https://example.com/",
    });
    try testing.expectEqual(@as(usize, 2), recorder.lifecycle.items.len);
    try testing.expectEqual(reg.LifecycleEvent.activate, recorder.lifecycle.items[1].event);
    try registry.lifecycleEventDone(recorder.lifecycle.items[1].op, false);
    try recorder.expectLog(&.{"1: worker 4 activated"});

    const registration = registry.matchRegistration("https://example.com", "https://example.com/any/page").?;
    try testing.expectEqual(worker_id, registration.active.?.id);
    try testing.expectEqual(reg.WorkerState.activated, registration.active.?.state);
    // The job finished at Install step 20: the queue is empty, nothing more
    // runs.
    try testing.expectEqual(@as(usize, 0), recorder.run_jobs.items.len);
}

test "registering the same script again resolves with the registration, and nothing installs" {
    var recorder: Recorder = .{ .allocator = testing.allocator };
    defer recorder.deinit();
    var registry = Registry.init(testing.allocator, recorder.effects(), 2);
    defer registry.deinit();
    const page = try addWindow(&registry, "https://example.com/page.html");

    try registerJob(&registry, page, "https://example.com/sw.js", "https://example.com/", 1);
    var plan = (try recorder.runQueuedJobs(&registry)).?;
    try answerFetch(&registry, &plan, "x", true);
    try registry.workerEvaluated(recorder.started.items[0], true, true);
    try registry.lifecycleEventDone(recorder.lifecycle.items[0].op, false);
    try registry.lifecycleEventDone(recorder.lifecycle.items[1].op, false);
    for (recorder.log.items) |line| testing.allocator.free(line);
    recorder.log.clearRetainingCapacity();

    // Register step 5.2: same script url, type and update via cache mode.
    try registerJob(&registry, page, "https://example.com/sw.js", "https://example.com/", 2);
    try testing.expect((try recorder.runQueuedJobs(&registry)) == null);
    try recorder.expectLog(&.{"1: resolve registration https://example.com/"});
    try testing.expectEqual(@as(usize, 1), recorder.started.items.len);
}

test "an update whose script is unchanged resolves without a new worker" {
    var recorder: Recorder = .{ .allocator = testing.allocator };
    defer recorder.deinit();
    var registry = Registry.init(testing.allocator, recorder.effects(), 3);
    defer registry.deinit();
    const page = try addWindow(&registry, "https://example.com/page.html");
    try registerJob(&registry, page, "https://example.com/sw.js", "https://example.com/", 1);
    var plan = (try recorder.runQueuedJobs(&registry)).?;
    try answerFetch(&registry, &plan, "x", true);
    try registry.workerEvaluated(recorder.started.items[0], true, true);
    try registry.lifecycleEventDone(recorder.lifecycle.items[0].op, false);
    try registry.lifecycleEventDone(recorder.lifecycle.items[1].op, false);
    for (recorder.log.items) |line| testing.allocator.free(line);
    recorder.log.clearRetainingCapacity();

    const job = try registry.createJob(.{
        .job_type = .update,
        .storage_key = "https://example.com",
        .scope_url = "https://example.com/",
        .script_url = "https://example.com/sw.js",
        .client = .{ .environment = page.id, .promise = 3 },
        .referrer = page.creation_url,
    });
    try registry.scheduleJob(job);
    var update_plan = (try recorder.runQueuedJobs(&registry)).?;
    // The newest worker's script resource, for the byte-for-byte check.
    try testing.expectEqualStrings("x", update_plan.newest.?.resources[0].body);
    try answerFetch(&registry, &update_plan, "x", false);
    try recorder.expectLog(&.{"1: resolve registration https://example.com/"});
    try testing.expectEqual(@as(usize, 1), recorder.started.items.len);
}

test "a job that changes a registration's update via cache mode tells every realm of its origin before it resolves" {
    var recorder: Recorder = .{ .allocator = testing.allocator };
    defer recorder.deinit();
    var registry = Registry.init(testing.allocator, recorder.effects(), 13);
    defer registry.deinit();
    const page = try addWindow(&registry, "https://example.com/page.html");
    const frame = try addWindow(&registry, "https://example.com/frame.html");
    try registerJob(&registry, page, "https://example.com/sw.js", "https://example.com/", 1);
    var plan = (try recorder.runQueuedJobs(&registry)).?;
    try answerFetch(&registry, &plan, "x", true);
    try registry.workerEvaluated(recorder.started.items[0], true, true);
    try registry.lifecycleEventDone(recorder.lifecycle.items[0].op, false);
    try registry.lifecycleEventDone(recorder.lifecycle.items[1].op, false);
    for (recorder.log.items) |line| testing.allocator.free(line);
    recorder.log.clearRetainingCapacity();
    const registration_id = registry.getRegistration("https://example.com", "https://example.com/").?.id;
    const expected_none = try std.fmt.allocPrint(testing.allocator, "registration {d} update via cache none", .{registration_id});
    defer testing.allocator.free(expected_none);

    // Register again with the same script and "none": Register step 5 does
    // not match (another mode) and sets the registration's mode before
    // Update, as the browsers do (registry.zig register says why) - every
    // realm of the origin hears it, then the unchanged bytes resolve the
    // job's promise.
    const again = try registry.createJob(.{
        .job_type = .register,
        .storage_key = "https://example.com",
        .scope_url = "https://example.com/",
        .script_url = "https://example.com/sw.js",
        .update_via_cache = .none,
        .client = .{ .environment = page.id, .promise = 2 },
        .referrer = page.creation_url,
    });
    try registry.scheduleJob(again);
    var unchanged = (try recorder.runQueuedJobs(&registry)).?;
    const page_heard = try std.fmt.allocPrint(testing.allocator, "{d}: {s}", .{ page.id, expected_none });
    defer testing.allocator.free(page_heard);
    const frame_heard = try std.fmt.allocPrint(testing.allocator, "{d}: {s}", .{ frame.id, expected_none });
    defer testing.allocator.free(frame_heard);
    try recorder.expectLog(&.{ page_heard, frame_heard });
    try answerFetch(&registry, &unchanged, "x", false);
    try recorder.expectLog(&.{"1: resolve registration https://example.com/"});

    // The same mode again changes nothing, and nothing is told.
    try registry.scheduleJob(try registry.createJob(.{
        .job_type = .register,
        .storage_key = "https://example.com",
        .scope_url = "https://example.com/",
        .script_url = "https://example.com/sw.js",
        .update_via_cache = .none,
        .client = .{ .environment = page.id, .promise = 3 },
        .referrer = page.creation_url,
    }));
    try testing.expect((try recorder.runQueuedJobs(&registry)) == null);
    try recorder.expectLog(&.{"1: resolve registration https://example.com/"});

    // A new script with "all": Install step 3 sets the mode before Update
    // Registration State shows the installing worker.
    try registry.scheduleJob(try registry.createJob(.{
        .job_type = .register,
        .storage_key = "https://example.com",
        .scope_url = "https://example.com/",
        .script_url = "https://example.com/sw2.js",
        .update_via_cache = .all,
        .client = .{ .environment = page.id, .promise = 4 },
        .referrer = page.creation_url,
    }));
    var changed = (try recorder.runQueuedJobs(&registry)).?;
    try answerFetch(&registry, &changed, "y", true);
    try registry.workerEvaluated(recorder.started.items[1], true, true);
    try testing.expect(recorder.log.items.len >= 3);
    const expected_all = try std.fmt.allocPrint(testing.allocator, "{d}: registration {d} update via cache all", .{ page.id, registration_id });
    defer testing.allocator.free(expected_all);
    try testing.expectEqualStrings(expected_all, recorder.log.items[0]);
    try testing.expect(std.mem.endsWith(u8, recorder.log.items[1], "update via cache all"));
    try testing.expect(std.mem.indexOf(u8, recorder.log.items[2], "installing = ") != null);
    for (recorder.log.items) |line| testing.allocator.free(line);
    recorder.log.clearRetainingCapacity();
}

test "a register() that changes only the update via cache mode fetches with the new mode, and keeps it when it rejects" {
    var recorder: Recorder = .{ .allocator = testing.allocator };
    defer recorder.deinit();
    var registry = Registry.init(testing.allocator, recorder.effects(), 20);
    defer registry.deinit();
    const page = try addWindow(&registry, "https://example.com/page.html");
    try registerJob(&registry, page, "https://example.com/sw.js", "https://example.com/", 1);
    var plan = (try recorder.runQueuedJobs(&registry)).?;
    try answerFetch(&registry, &plan, "x", true);
    try registry.workerEvaluated(recorder.started.items[0], true, true);
    try registry.lifecycleEventDone(recorder.lifecycle.items[0].op, false);
    try registry.lifecycleEventDone(recorder.lifecycle.items[1].op, false);
    for (recorder.log.items) |line| testing.allocator.free(line);
    recorder.log.clearRetainingCapacity();
    const registration = registry.getRegistration("https://example.com", "https://example.com/").?;
    try testing.expectEqual(reg.UpdateViaCache.imports, registration.update_via_cache);

    // The same script with "all": the registration takes "all" before
    // Update's fetch, whose request then may use the HTTP cache - what the
    // WPT's "-then-all" subtests expect of all three browsers.
    try registry.scheduleJob(try registry.createJob(.{
        .job_type = .register,
        .storage_key = "https://example.com",
        .scope_url = "https://example.com/",
        .script_url = "https://example.com/sw.js",
        .update_via_cache = .all,
        .client = .{ .environment = page.id, .promise = 2 },
        .referrer = page.creation_url,
    }));
    var cached = (try recorder.runQueuedJobs(&registry)).?;
    defer cached.deinit(testing.allocator);
    try testing.expectEqual(reg.UpdateViaCache.all, registration.update_via_cache);
    try testing.expect(!cached.bypass_http_cache);
    // The fetch fails: register() rejects, and the mode stays "all"
    // (Chrome, Firefox and Safari all fail "updateViaCache is not updated if
    // register() rejects").
    var failed: reg.FetchOutcome = .{ .failure = .network };
    try registry.updateFetched(cached.job, &failed);
    try testing.expectEqual(reg.UpdateViaCache.all, registration.update_via_cache);
    const told = try std.fmt.allocPrint(testing.allocator, "{d}: registration {d} update via cache all", .{ page.id, registration.id });
    defer testing.allocator.free(told);
    try recorder.expectLog(&.{ told, "1: reject type_error" });
}

test "a script that cannot be fetched rejects with a TypeError and leaves no registration" {
    var recorder: Recorder = .{ .allocator = testing.allocator };
    defer recorder.deinit();
    var registry = Registry.init(testing.allocator, recorder.effects(), 4);
    defer registry.deinit();
    const page = try addWindow(&registry, "https://example.com/page.html");
    try registerJob(&registry, page, "https://example.com/missing.js", "https://example.com/", 1);
    var plan = (try recorder.runQueuedJobs(&registry)).?;
    defer plan.deinit(testing.allocator);
    var outcome: reg.FetchOutcome = .{ .failure = .network };
    try registry.updateFetched(plan.job, &outcome);
    try recorder.expectLog(&.{"1: reject type_error"});
    try testing.expect(registry.getRegistration("https://example.com", "https://example.com/") == null);

    // A refused MIME type or scope: the SecurityError wins.
    try registerJob(&registry, page, "https://example.com/bad-mime.js", "https://example.com/", 2);
    var plan2 = (try recorder.runQueuedJobs(&registry)).?;
    defer plan2.deinit(testing.allocator);
    var refused: reg.FetchOutcome = .{ .failure = .security };
    try registry.updateFetched(plan2.job, &refused);
    try recorder.expectLog(&.{"1: reject security_error"});
}

test "Register's security checks: an untrustworthy origin, a cross-origin script or scope" {
    var recorder: Recorder = .{ .allocator = testing.allocator };
    defer recorder.deinit();
    var registry = Registry.init(testing.allocator, recorder.effects(), 5);
    defer registry.deinit();
    const page = try addWindow(&registry, "https://example.com/page.html");

    try registerJob(&registry, page, "http://example.com/sw.js", "http://example.com/", 1);
    try testing.expect((try recorder.runQueuedJobs(&registry)) == null);
    try registerJob(&registry, page, "https://other.com/sw.js", "https://example.com/", 2);
    try testing.expect((try recorder.runQueuedJobs(&registry)) == null);
    try registerJob(&registry, page, "https://example.com/sw.js", "https://other.com/", 3);
    try testing.expect((try recorder.runQueuedJobs(&registry)) == null);
    try recorder.expectLog(&.{ "1: reject security_error", "1: reject security_error", "1: reject security_error" });
}

test "Schedule Job: an equivalent job joins the last one; a different one waits its turn" {
    var recorder: Recorder = .{ .allocator = testing.allocator };
    defer recorder.deinit();
    var registry = Registry.init(testing.allocator, recorder.effects(), 6);
    defer registry.deinit();
    const page = try addWindow(&registry, "https://example.com/page.html");
    const other = try addWindow(&registry, "https://example.com/other.html");

    try registerJob(&registry, page, "https://example.com/sw.js", "https://example.com/", 1);
    try registerJob(&registry, other, "https://example.com/sw.js", "https://example.com/", 2);
    try registerJob(&registry, page, "https://example.com/sw2.js", "https://example.com/", 3);
    // Only the first job's Run Job was queued.
    try testing.expectEqual(@as(usize, 1), recorder.run_jobs.items.len);
    const queue_key = try Registry.jobQueueKey(testing.allocator, "https://example.com", "https://example.com/");
    defer testing.allocator.free(queue_key);
    const queue = registry.job_queues.get(queue_key).?;
    try testing.expectEqual(@as(usize, 2), queue.items.len);
    try testing.expectEqual(@as(usize, 1), queue.items[0].equivalent.items.len);

    var plan = (try recorder.runQueuedJobs(&registry)).?;
    try answerFetch(&registry, &plan, "x", true);
    try registry.workerEvaluated(recorder.started.items[0], true, true);
    // Both clients' promises resolve with the registration.
    try recorder.expectLog(&.{
        "1: installing = 7",
        "2: installing = 7",
        "1: worker 7 installing",
        "2: worker 7 installing",
        "1: resolve registration https://example.com/",
        "2: resolve registration https://example.com/",
        "1: updatefound",
        "2: updatefound",
    });
    try registry.lifecycleEventDone(recorder.lifecycle.items[0].op, false);
    // Install step 20 finished the job: the next one is queued.
    try testing.expectEqual(@as(usize, 1), recorder.run_jobs.items.len);
    for (recorder.log.items) |line| testing.allocator.free(line);
    recorder.log.clearRetainingCapacity();
    var plan2 = (try recorder.runQueuedJobs(&registry)).?;
    defer plan2.deinit(testing.allocator);
    try testing.expectEqualStrings("https://example.com/sw2.js", plan2.script_url);
}

test "an install event that fails leaves the worker redundant and removes a new registration" {
    var recorder: Recorder = .{ .allocator = testing.allocator };
    defer recorder.deinit();
    var registry = Registry.init(testing.allocator, recorder.effects(), 7);
    defer registry.deinit();
    const page = try addWindow(&registry, "https://example.com/page.html");
    try registerJob(&registry, page, "https://example.com/sw.js", "https://example.com/s/", 1);
    var plan = (try recorder.runQueuedJobs(&registry)).?;
    try answerFetch(&registry, &plan, "x", true);
    const worker_id = recorder.started.items[0];
    try registry.workerEvaluated(worker_id, true, true);
    for (recorder.log.items) |line| testing.allocator.free(line);
    recorder.log.clearRetainingCapacity();

    try registry.lifecycleEventDone(recorder.lifecycle.items[0].op, true);
    // Install step 12.2's installing = null is posted before 12.1's
    // statechange to "redundant": the realm's reactions to the statechange
    // read installing as null, as Chrome, Firefox and Safari show it (GH
    // #419; registry.zig installFinish says why).
    try recorder.expectLog(&.{ "1: installing = 0", "1: worker 4 redundant" });
    try testing.expect(registry.getRegistration("https://example.com", "https://example.com/s/") == null);
    try testing.expectEqual(worker_id, recorder.terminated.items[0]);
    // Its thread's end frees what is left of it.
    try registry.workerEnded(worker_id);
    try testing.expect(registry.findWorker(worker_id) == null);
}

test "a waiting worker activates only once no client uses the registration, or with skipWaiting" {
    var recorder: Recorder = .{ .allocator = testing.allocator };
    defer recorder.deinit();
    var registry = Registry.init(testing.allocator, recorder.effects(), 8);
    defer registry.deinit();
    const page = try addWindow(&registry, "https://example.com/page.html");
    try registerJob(&registry, page, "https://example.com/sw.js", "https://example.com/", 1);
    var plan = (try recorder.runQueuedJobs(&registry)).?;
    try answerFetch(&registry, &plan, "v1", true);
    const first = recorder.started.items[0];
    try registry.workerEvaluated(first, true, true);
    try registry.lifecycleEventDone(recorder.lifecycle.items[0].op, false);
    try registry.lifecycleEventDone(recorder.lifecycle.items[1].op, false);

    // The page is controlled by the first worker.
    try registry.claim(first);
    const registration = registry.getRegistration("https://example.com", "https://example.com/").?;
    try testing.expectEqual(first, page.active_worker.?.id);

    // A new script installs, and waits.
    try registerJob(&registry, page, "https://example.com/sw2.js", "https://example.com/", 2);
    var plan2 = (try recorder.runQueuedJobs(&registry)).?;
    try answerFetch(&registry, &plan2, "v2", true);
    const second = recorder.started.items[1];
    try registry.workerEvaluated(second, true, true);
    try registry.lifecycleEventDone(recorder.lifecycle.items[2].op, false);
    try testing.expectEqual(second, registration.waiting.?.id);
    try testing.expectEqual(first, registration.active.?.id);

    // skipWaiting(): it activates, and the page hears controllerchange.
    for (recorder.log.items) |line| testing.allocator.free(line);
    recorder.log.clearRetainingCapacity();
    try registry.skipWaiting(second);
    try testing.expectEqual(second, registration.active.?.id);
    try testing.expectEqual(second, page.active_worker.?.id);
    // Activate step 8's controllerchange names the new controller in the
    // state step 5 gave it - "activating" - whatever state it is in by the
    // time the page's task runs (skip-waiting-using-registration.https.html:
    // "Controller state should be activating").
    const expected_change = try std.fmt.allocPrint(testing.allocator, "1: controllerchange {d} activating", .{second});
    defer testing.allocator.free(expected_change);
    var saw_change = false;
    for (recorder.log.items) |line| {
        if (std.mem.eql(u8, line, expected_change)) saw_change = true;
    }
    try testing.expect(saw_change);
    try testing.expectEqual(first, recorder.terminated.items[recorder.terminated.items.len - 1]);
}

test "unregister resolves true, and with no client the registration is cleared" {
    var recorder: Recorder = .{ .allocator = testing.allocator };
    defer recorder.deinit();
    var registry = Registry.init(testing.allocator, recorder.effects(), 9);
    defer registry.deinit();
    const page = try addWindow(&registry, "https://example.com/page.html");
    try registerJob(&registry, page, "https://example.com/sw.js", "https://example.com/", 1);
    var plan = (try recorder.runQueuedJobs(&registry)).?;
    try answerFetch(&registry, &plan, "x", true);
    const worker_id = recorder.started.items[0];
    try registry.workerEvaluated(worker_id, true, true);
    try registry.lifecycleEventDone(recorder.lifecycle.items[0].op, false);
    try registry.lifecycleEventDone(recorder.lifecycle.items[1].op, false);
    for (recorder.log.items) |line| testing.allocator.free(line);
    recorder.log.clearRetainingCapacity();

    const job = try registry.createJob(.{
        .job_type = .unregister,
        .storage_key = "https://example.com",
        .scope_url = "https://example.com/",
        .client = .{ .environment = page.id, .promise = 2 },
        .referrer = page.creation_url,
    });
    try registry.scheduleJob(job);
    try testing.expect((try recorder.runQueuedJobs(&registry)) == null);
    // The active slot is cleared before the worker's statechange (registry
    // clearRegistration says why: all three browsers show it so).
    try recorder.expectLog(&.{ "1: resolve true", "1: active = 0", "1: worker 4 redundant" });
    try testing.expect(registry.getRegistration("https://example.com", "https://example.com/") == null);
    try registry.workerEnded(worker_id);
    try testing.expect(registry.findWorker(worker_id) == null);

    // A second unregister finds nothing: false.
    const again = try registry.createJob(.{
        .job_type = .unregister,
        .storage_key = "https://example.com",
        .scope_url = "https://example.com/",
        .client = .{ .environment = page.id, .promise = 3 },
        .referrer = page.creation_url,
    });
    try registry.scheduleJob(again);
    try testing.expect((try recorder.runQueuedJobs(&registry)) == null);
    try recorder.expectLog(&.{"1: resolve false"});
}

/// A registration at https://example.com/ with an active worker, and two
/// windows of the origin: `page` (uncontrolled) and `kept`, controlled by the
/// active worker. The log is empty.
const KeptFixture = struct {
    page: *reg.Environment,
    kept: *reg.Environment,
    worker_id: u64,

    fn make(recorder: *Recorder, registry: *Registry) !KeptFixture {
        const page = try addWindow(registry, "https://example.com/page.html");
        const kept = try addWindow(registry, "https://example.com/kept.html");
        try registerJob(registry, page, "https://example.com/sw.js", "https://example.com/", 1);
        var plan = (try recorder.runQueuedJobs(registry)).?;
        try answerFetch(registry, &plan, "x", true);
        const worker_id = recorder.started.items[0];
        try registry.workerEvaluated(worker_id, true, true);
        try registry.lifecycleEventDone(recorder.lifecycle.items[0].op, false);
        try registry.lifecycleEventDone(recorder.lifecycle.items[1].op, false);
        registry.setActiveWorker(kept, registry.findWorker(worker_id).?);
        for (recorder.log.items) |line| testing.allocator.free(line);
        recorder.log.clearRetainingCapacity();
        return .{ .page = page, .kept = kept, .worker_id = worker_id };
    }

    fn unregister(self: KeptFixture, recorder: *Recorder, registry: *Registry, promise: u64) !void {
        try registry.scheduleJob(try registry.createJob(.{
            .job_type = .unregister,
            .storage_key = "https://example.com",
            .scope_url = "https://example.com/",
            .client = .{ .environment = self.page.id, .promise = promise },
            .referrer = self.page.creation_url,
        }));
        try testing.expect((try recorder.runQueuedJobs(registry)) == null);
    }
};

/// "<environment>: worker <id> redundant", for an expected log.
const RedundantLines = struct {
    buffers: [2][64]u8,

    fn of(self: *RedundantLines, environment: u64, worker_id: u64) []const u8 {
        const index: usize = @intCast(environment - 1);
        return std.fmt.bufPrint(&self.buffers[index], "{d}: worker {d} redundant", .{ environment, worker_id }) catch unreachable;
    }
};

test "a client the back/forward cache keeps is not using its registration: unregister clears it, and the kept client hears the clear" {
    var recorder: Recorder = .{ .allocator = testing.allocator };
    defer recorder.deinit();
    var registry = Registry.init(testing.allocator, recorder.effects(), 14);
    defer registry.deinit();
    const fixture = try KeptFixture.make(&recorder, &registry);
    registry.setEnvironmentCached(fixture.kept, true);
    try fixture.unregister(&recorder, &registry, 2);
    // Cleared at once: both windows hear the active worker go. The kept one
    // cannot answer: it is told first that it is evicted, and why -
    // "serviceworker-unregistered" (GitHub #596; realm.zig deliver).
    var lines: RedundantLines = undefined;
    try recorder.expectLog(&.{ "1: resolve true", "2: evict unregistered", "1: active = 0", "2: active = 0", lines.of(1, fixture.worker_id), lines.of(2, fixture.worker_id) });
}

test "a controlled client entering the back/forward cache after unregister clears the registration" {
    var recorder: Recorder = .{ .allocator = testing.allocator };
    defer recorder.deinit();
    var registry = Registry.init(testing.allocator, recorder.effects(), 16);
    defer registry.deinit();
    const fixture = try KeptFixture.make(&recorder, &registry);
    try fixture.unregister(&recorder, &registry, 2);
    try recorder.expectLog(&.{"1: resolve true"});
    // Kept now: no client uses it, and it is unregistered - cleared, the
    // kept client evicted first, saying why (Chromium: OnNoControllees
    // clears it, and Doom tells the cached controllee
    // kServiceWorkerUnregistration).
    registry.setEnvironmentCached(fixture.kept, true);
    var lines: RedundantLines = undefined;
    try recorder.expectLog(&.{ "2: evict unregistered", "1: active = 0", "2: active = 0", lines.of(1, fixture.worker_id), lines.of(2, fixture.worker_id) });
}

test "a restored client is using its registration again: unregister leaves it" {
    var recorder: Recorder = .{ .allocator = testing.allocator };
    defer recorder.deinit();
    var registry = Registry.init(testing.allocator, recorder.effects(), 17);
    defer registry.deinit();
    const fixture = try KeptFixture.make(&recorder, &registry);
    registry.setEnvironmentCached(fixture.kept, true);
    registry.setEnvironmentCached(fixture.kept, false);
    try fixture.unregister(&recorder, &registry, 2);
    try recorder.expectLog(&.{"1: resolve true"});
    try testing.expect(registry.findWorker(fixture.worker_id) != null);
}

test "a client restored after its registration was cleared while it was kept loses its controller and hears controllerchange" {
    var recorder: Recorder = .{ .allocator = testing.allocator };
    defer recorder.deinit();
    var registry = Registry.init(testing.allocator, recorder.effects(), 18);
    defer registry.deinit();
    const fixture = try KeptFixture.make(&recorder, &registry);
    registry.setEnvironmentCached(fixture.kept, true);
    try fixture.unregister(&recorder, &registry, 2);
    var lines: RedundantLines = undefined;
    try recorder.expectLog(&.{ "1: resolve true", "2: evict unregistered", "1: active = 0", "2: active = 0", lines.of(1, fixture.worker_id), lines.of(2, fixture.worker_id) });
    // Shown again before the delivery that would have evicted it ran: its
    // controller went redundant while it was kept, so it has none now and
    // hears so (Chromium's NotifyControllerLost, which a doomed version's
    // controllees get).
    registry.setEnvironmentCached(fixture.kept, false);
    try recorder.expectLog(&.{"2: controllerchange 0 none"});
    try testing.expect(fixture.kept.active_worker == null);
}

test "a client restored while its controller is still active keeps it, and hears nothing" {
    var recorder: Recorder = .{ .allocator = testing.allocator };
    defer recorder.deinit();
    var registry = Registry.init(testing.allocator, recorder.effects(), 19);
    defer registry.deinit();
    const fixture = try KeptFixture.make(&recorder, &registry);
    registry.setEnvironmentCached(fixture.kept, true);
    registry.setEnvironmentCached(fixture.kept, false);
    try recorder.expectLog(&.{});
    try testing.expectEqual(fixture.worker_id, fixture.kept.active_worker.?.id);
}

/// The index of `line` in the recorder's log, or null.
fn indexOfLine(recorder: *const Recorder, line: []const u8) ?usize {
    for (recorder.log.items, 0..) |got, i| if (std.mem.eql(u8, got, line)) return i;
    return null;
}

// GitHub #596: a step that changes what a kept client uses tells it first
// that it is evicted, and why - the cause, not whichever delivery reaches it
// first (Chromium evicts at the same steps: ServiceWorkerRegistration::
// ClaimClients, ActivateWaitingVersion, ServiceWorkerVersion::Doom).

test "nrr2: claim() reaching a kept client evicts it, saying claimed, before its controllerchange" {
    var recorder: Recorder = .{ .allocator = testing.allocator };
    defer recorder.deinit();
    var registry = Registry.init(testing.allocator, recorder.effects(), 31);
    defer registry.deinit();
    const fixture = try KeptFixture.make(&recorder, &registry);
    // Kept while uncontrolled: the claim is what makes it controlled.
    registry.setActiveWorker(fixture.kept, null);
    registry.setEnvironmentCached(fixture.kept, true);
    try registry.claim(fixture.worker_id);
    var buffers: [2][64]u8 = undefined;
    const change1 = try std.fmt.bufPrint(&buffers[0], "1: controllerchange {d} activated", .{fixture.worker_id});
    const change2 = try std.fmt.bufPrint(&buffers[1], "2: controllerchange {d} activated", .{fixture.worker_id});
    try recorder.expectLog(&.{ change1, "2: evict claimed", change2 });
}

test "nrr2: a claim of a client that is not kept evicts nothing" {
    var recorder: Recorder = .{ .allocator = testing.allocator };
    defer recorder.deinit();
    var registry = Registry.init(testing.allocator, recorder.effects(), 32);
    defer registry.deinit();
    const fixture = try KeptFixture.make(&recorder, &registry);
    registry.setActiveWorker(fixture.kept, null);
    try registry.claim(fixture.worker_id);
    var buffers: [2][64]u8 = undefined;
    const change1 = try std.fmt.bufPrint(&buffers[0], "1: controllerchange {d} activated", .{fixture.worker_id});
    const change2 = try std.fmt.bufPrint(&buffers[1], "2: controllerchange {d} activated", .{fixture.worker_id});
    try recorder.expectLog(&.{ change1, change2 });
}

test "nrr2: a newer version activating evicts the kept clients of the one it replaces, saying version_activated, before the old one goes redundant" {
    var recorder: Recorder = .{ .allocator = testing.allocator };
    defer recorder.deinit();
    var registry = Registry.init(testing.allocator, recorder.effects(), 33);
    defer registry.deinit();
    const fixture = try KeptFixture.make(&recorder, &registry);
    registry.setEnvironmentCached(fixture.kept, true);
    // A second version installs: no client uses the registration (the page
    // is uncontrolled, the kept client is kept), so it activates at once.
    try registerJob(&registry, fixture.page, "https://example.com/sw2.js", "https://example.com/", 2);
    var plan = (try recorder.runQueuedJobs(&registry)).?;
    try answerFetch(&registry, &plan, "v2", true);
    const second = recorder.started.items[recorder.started.items.len - 1];
    try registry.workerEvaluated(second, true, true);
    try registry.lifecycleEventDone(recorder.lifecycle.items[recorder.lifecycle.items.len - 1].op, false);
    const registration = registry.getRegistration("https://example.com", "https://example.com/").?;
    try testing.expectEqual(second, registration.active.?.id);

    var buffer: [64]u8 = undefined;
    const old_redundant = try std.fmt.bufPrint(&buffer, "2: worker {d} redundant", .{fixture.worker_id});
    const evicted = indexOfLine(&recorder, "2: evict version_activated") orelse {
        try recorder.expectLog(&.{ "2: evict version_activated", "..." });
        return error.NotEvicted;
    };
    const redundant = indexOfLine(&recorder, old_redundant) orelse return error.NoRedundant;
    try testing.expect(evicted < redundant);
    // Once, and only the kept client.
    var evictions: usize = 0;
    for (recorder.log.items) |line| {
        if (std.mem.indexOf(u8, line, ": evict ") != null) evictions += 1;
    }
    try testing.expectEqual(@as(usize, 1), evictions);
}

test "nrr2: a registration cleared while a kept client is controlled by it evicts the client, saying unregistered, and evicts no client it does not control" {
    var recorder: Recorder = .{ .allocator = testing.allocator };
    defer recorder.deinit();
    var registry = Registry.init(testing.allocator, recorder.effects(), 34);
    defer registry.deinit();
    const fixture = try KeptFixture.make(&recorder, &registry);
    // A third window of the origin, kept too, that never used the worker.
    const other = try addWindow(&registry, "https://example.com/other.html");
    registry.setEnvironmentCached(other, true);
    registry.setEnvironmentCached(fixture.kept, true);
    try fixture.unregister(&recorder, &registry, 2);
    try testing.expect(indexOfLine(&recorder, "2: evict unregistered") != null);
    var buffer: [16]u8 = undefined;
    const other_evicted = try std.fmt.bufPrint(&buffer, "{d}: evict", .{other.id});
    for (recorder.log.items) |line| try testing.expect(!std.mem.startsWith(u8, line, other_evicted));
}

test "an environment that ends while it is controlled lets a waiting worker activate" {
    var recorder: Recorder = .{ .allocator = testing.allocator };
    defer recorder.deinit();
    var registry = Registry.init(testing.allocator, recorder.effects(), 10);
    defer registry.deinit();
    const page = try addWindow(&registry, "https://example.com/page.html");
    const frame = try addWindow(&registry, "https://example.com/frame.html");
    try registerJob(&registry, page, "https://example.com/sw.js", "https://example.com/", 1);
    var plan = (try recorder.runQueuedJobs(&registry)).?;
    try answerFetch(&registry, &plan, "v1", true);
    const first = recorder.started.items[0];
    try registry.workerEvaluated(first, true, true);
    try registry.lifecycleEventDone(recorder.lifecycle.items[0].op, false);
    try registry.lifecycleEventDone(recorder.lifecycle.items[1].op, false);
    try registry.claim(first);

    try registerJob(&registry, page, "https://example.com/sw2.js", "https://example.com/", 2);
    var plan2 = (try recorder.runQueuedJobs(&registry)).?;
    try answerFetch(&registry, &plan2, "v2", true);
    const second = recorder.started.items[1];
    try registry.workerEvaluated(second, true, true);
    try registry.lifecycleEventDone(recorder.lifecycle.items[2].op, false);
    const registration = registry.getRegistration("https://example.com", "https://example.com/").?;
    try testing.expectEqual(second, registration.waiting.?.id);

    // One client leaves: the other still uses it.
    registry.removeEnvironment(frame);
    try testing.expectEqual(second, registration.waiting.?.id);
    // The last one leaves: Handle Service Worker Client Unload activates.
    registry.removeEnvironment(page);
    try testing.expectEqual(second, registration.active.?.id);
}

/// Register, install and activate `script` at `scope_url` for `page`: the
/// worker's id.
fn installAndActivate(recorder: *Recorder, registry: *Registry, page: *reg.Environment, script: []const u8, scope_url: []const u8, body: []const u8) !u64 {
    try registerJob(registry, page, script, scope_url, 1);
    var plan = (try recorder.runQueuedJobs(registry)).?;
    try answerFetch(registry, &plan, body, true);
    const worker_id = recorder.started.items[recorder.started.items.len - 1];
    try registry.workerEvaluated(worker_id, true, true);
    try registry.lifecycleEventDone(recorder.lifecycle.items[recorder.lifecycle.items.len - 1].op, false);
    try registry.lifecycleEventDone(recorder.lifecycle.items[recorder.lifecycle.items.len - 1].op, false);
    for (recorder.log.items) |line| testing.allocator.free(line);
    recorder.log.clearRetainingCapacity();
    return worker_id;
}

test "Soft Update schedules an update job with no client for the newest worker" {
    var recorder: Recorder = .{ .allocator = testing.allocator };
    defer recorder.deinit();
    var registry = Registry.init(testing.allocator, recorder.effects(), 11);
    defer registry.deinit();
    const page = try addWindow(&registry, "https://example.com/page.html");
    _ = try installAndActivate(&recorder, &registry, page, "https://example.com/sw.js", "https://example.com/", "v1");
    const registration = registry.getRegistration("https://example.com", "https://example.com/").?;
    registration.update_via_cache = .none;

    try registry.softUpdate(registration, true);
    // Schedule Job step 5: Run Job queued for its scope.
    try testing.expectEqual(@as(usize, 1), recorder.run_jobs.items.len);
    var plan = (try recorder.runQueuedJobs(&registry)).?;
    defer plan.deinit(testing.allocator);
    try testing.expectEqualStrings("https://example.com/sw.js", plan.script_url);
    // Its force bypass cache flag, and the fetch hook's step 2.
    try testing.expect(plan.bypass_http_cache);
    try testing.expect(plan.bypass_http_cache_for_imports);
    // No client: nothing to hear its promise.
    try testing.expect(plan.fetch_client == null);
}

test "importScripts in a service worker: fetched while installing, then answered from the map" {
    var recorder: Recorder = .{ .allocator = testing.allocator };
    defer recorder.deinit();
    var registry = Registry.init(testing.allocator, recorder.effects(), 12);
    defer registry.deinit();
    const page = try addWindow(&registry, "https://example.com/page.html");
    try registerJob(&registry, page, "https://example.com/sw.js", "https://example.com/", 1);
    var plan = (try recorder.runQueuedJobs(&registry)).?;
    try answerFetch(&registry, &plan, "importScripts('a.js')", true);
    const worker_id = recorder.started.items[0];

    // Parsed (its script runs): steps 6-9 fetch, with no-cache only for the
    // reasons of step 8.
    switch (try registry.importStep(worker_id, "https://example.com/a.js")) {
        .fetch => |f| try testing.expect(!f.bypass_http_cache),
        else => return error.TestUnexpectedResult,
    }
    try registry.addImportedScript(worker_id, .{
        .url = try testing.allocator.dupe(u8, "https://example.com/a.js"),
        .body = try testing.allocator.dupe(u8, "var a;"),
        .content_type = try testing.allocator.dupe(u8, "text/javascript"),
    }, true);
    const worker = registry.findWorker(worker_id).?;
    try testing.expect(worker.classic_scripts_imported);
    try testing.expectEqual(@as(usize, 2), worker.used_scripts.items.len);

    // Step 5: the same URL again is the stored response.
    switch (try registry.importStep(worker_id, "https://example.com/a.js")) {
        .stored => |stored| {
            var copy = stored;
            defer copy.deinit(testing.allocator);
            try testing.expectEqualStrings("var a;", copy.body);
        },
        else => return error.TestUnexpectedResult,
    }

    // Installed: a URL the map lacks is a network error (step 4).
    try registry.workerEvaluated(worker_id, true, true);
    try registry.lifecycleEventDone(recorder.lifecycle.items[0].op, false);
    try testing.expect(worker.state != .parsed and worker.state != .installing);
    try testing.expect((try registry.importStep(worker_id, "https://example.com/b.js")) == .network_error);
    switch (try registry.importStep(worker_id, "https://example.com/a.js")) {
        .stored => |stored| {
            var copy = stored;
            copy.deinit(testing.allocator);
        },
        else => return error.TestUnexpectedResult,
    }
}

test "a module worker's imported modules join its script resource map while it is parsed or installing - not after" {
    var recorder: Recorder = .{ .allocator = testing.allocator };
    defer recorder.deinit();
    var registry = Registry.init(testing.allocator, recorder.effects(), 13);
    defer registry.deinit();
    const page = try addWindow(&registry, "https://example.com/page.html");
    try registerJob(&registry, page, "https://example.com/sw.mjs", "https://example.com/", 1);
    var plan = (try recorder.runQueuedJobs(&registry)).?;
    try answerFetch(&registry, &plan, "import './dep.mjs';", true);
    const worker_id = recorder.started.items[0];

    // Parsed: its graph's fetch of dep.mjs is kept - but no classic script
    // was imported.
    try registry.addModuleScript(worker_id, .{
        .url = try testing.allocator.dupe(u8, "https://example.com/dep.mjs"),
        .body = try testing.allocator.dupe(u8, "export {};"),
        .content_type = try testing.allocator.dupe(u8, "text/javascript"),
    });
    const worker = registry.findWorker(worker_id).?;
    try testing.expect(!worker.classic_scripts_imported);
    try testing.expectEqual(@as(usize, 2), worker.resources.items.len);
    try testing.expectEqualStrings("export {};", worker.resource("https://example.com/dep.mjs").?.body);

    // Installed: a later run's fetch changes nothing - the map is the
    // installed one, which an update compares against.
    try registry.workerEvaluated(worker_id, true, true);
    try registry.lifecycleEventDone(recorder.lifecycle.items[0].op, false);
    try registry.addModuleScript(worker_id, .{
        .url = try testing.allocator.dupe(u8, "https://example.com/dep.mjs"),
        .body = try testing.allocator.dupe(u8, "export const later = 1;"),
        .content_type = try testing.allocator.dupe(u8, "text/javascript"),
    });
    try testing.expectEqualStrings("export {};", worker.resource("https://example.com/dep.mjs").?.body);
    try testing.expectEqual(@as(usize, 2), worker.resources.items.len);
}

test "a running worker with nothing left to do is reported idle" {
    var recorder: Recorder = .{ .allocator = testing.allocator };
    defer recorder.deinit();
    var registry = Registry.init(testing.allocator, recorder.effects(), 13);
    defer registry.deinit();
    const page = try addWindow(&registry, "https://example.com/page.html");
    try registerJob(&registry, page, "https://example.com/sw.js", "https://example.com/", 1);
    var plan = (try recorder.runQueuedJobs(&registry)).?;
    try answerFetch(&registry, &plan, "x", true);
    const worker_id = recorder.started.items[0];
    try registry.workerEvaluated(worker_id, true, true);
    // Its install event is pending: not idle.
    try testing.expectEqual(@as(usize, 0), recorder.idled.items.len);
    try registry.lifecycleEventDone(recorder.lifecycle.items[0].op, false);
    // Then its activate event.
    try testing.expectEqual(@as(usize, 0), recorder.idled.items.len);
    try registry.lifecycleEventDone(recorder.lifecycle.items[1].op, false);
    try testing.expectEqual(@as(usize, 1), recorder.idled.items.len);
    try testing.expectEqual(worker_id, recorder.idled.items[0]);
    // An extended event keeps it busy until it settles.
    try registry.extendedEventsChanged(worker_id, 1);
    try testing.expect(!registry.isIdle(registry.findWorker(worker_id).?));
    try registry.extendedEventsChanged(worker_id, 0);
    try testing.expectEqual(@as(usize, 2), recorder.idled.items.len);
    // Terminated for it, it is stopped - not idle, and nothing waits.
    try registry.workerEnded(worker_id);
    try testing.expect(!registry.isIdle(registry.findWorker(worker_id).?));
}

// ============================================================================
// Functional events (postMessage's message event) and client queries
// ============================================================================

test "a message to a running worker is handed over at once, and is in flight until it is done" {
    var recorder: Recorder = .{ .allocator = testing.allocator };
    defer recorder.deinit();
    var registry = Registry.init(testing.allocator, recorder.effects(), 21);
    defer registry.deinit();
    const page = try addWindow(&registry, "https://example.com/page.html");
    const worker_id = try installAndActivate(&recorder, &registry, page, "https://example.com/sw.js", "https://example.com/", "v1");
    const worker = registry.findWorker(worker_id).?;
    const idled_before = recorder.idled.items.len;

    // postMessage step 6.1: Run Service Worker - it is running, so the
    // owner's waiter is answered at once.
    try registry.runServiceWorker(worker, false, .{ .other = 77 });
    try testing.expectEqual(@as(usize, 1), recorder.answered.items.len);
    try testing.expectEqual(@as(u64, 77), recorder.answered.items[0].waiter);
    try testing.expect(recorder.answered.items[0].ok);
    try testing.expectEqual(@as(u32, 1), worker.events_in_flight);
    // A worker with an event in flight has pending events: not idle.
    try testing.expect(!reg.serviceWorkerHasNoPendingEvents(worker));
    try testing.expect(!registry.isIdle(worker));

    try registry.functionalEventDone(worker_id, worker.run_generation);
    try testing.expectEqual(@as(u32, 0), worker.events_in_flight);
    try testing.expectEqual(idled_before + 1, recorder.idled.items.len);
}

test "a message to a stopped worker starts it, and is answered once its script has run" {
    var recorder: Recorder = .{ .allocator = testing.allocator };
    defer recorder.deinit();
    var registry = Registry.init(testing.allocator, recorder.effects(), 22);
    defer registry.deinit();
    const page = try addWindow(&registry, "https://example.com/page.html");
    const worker_id = try installAndActivate(&recorder, &registry, page, "https://example.com/sw.js", "https://example.com/", "v1");
    const worker = registry.findWorker(worker_id).?;
    // Terminated (idle): stopped.
    try registry.workerEnded(worker_id);
    const started_before = recorder.started.items.len;

    try registry.runServiceWorker(worker, false, .{ .other = 5 });
    try testing.expectEqual(started_before + 1, recorder.started.items.len);
    try testing.expectEqual(@as(usize, 0), recorder.answered.items.len);
    try registry.workerEvaluated(worker_id, true, true);
    try testing.expectEqual(@as(usize, 1), recorder.answered.items.len);
    try testing.expect(recorder.answered.items[0].ok);
    try testing.expectEqual(@as(u32, 1), worker.events_in_flight);

    // A start that fails answers with failure, and nothing is in flight.
    try registry.functionalEventDone(worker_id, worker.run_generation);
    try registry.workerEnded(worker_id);
    try registry.runServiceWorker(worker, false, .{ .other = 6 });
    try registry.workerEvaluated(worker_id, false, true);
    try testing.expectEqual(@as(usize, 2), recorder.answered.items.len);
    try testing.expect(!recorder.answered.items[1].ok);
    try testing.expectEqual(@as(u32, 0), worker.events_in_flight);
}

test "an event in flight from an earlier run of the worker does not end one of this run" {
    var recorder: Recorder = .{ .allocator = testing.allocator };
    defer recorder.deinit();
    var registry = Registry.init(testing.allocator, recorder.effects(), 23);
    defer registry.deinit();
    const page = try addWindow(&registry, "https://example.com/page.html");
    const worker_id = try installAndActivate(&recorder, &registry, page, "https://example.com/sw.js", "https://example.com/", "v1");
    const worker = registry.findWorker(worker_id).?;
    try registry.runServiceWorker(worker, false, .{ .other = 1 });
    const first_run = worker.run_generation;
    // The worker ends with the event in flight, and starts again for another.
    try registry.workerEnded(worker_id);
    try testing.expectEqual(@as(u32, 0), worker.events_in_flight);
    try registry.runServiceWorker(worker, false, .{ .other = 2 });
    try registry.workerEvaluated(worker_id, true, true);
    try testing.expect(worker.run_generation != first_run);
    try testing.expectEqual(@as(u32, 1), worker.events_in_flight);
    // The first run's late end changes nothing.
    try registry.functionalEventDone(worker_id, first_run);
    try testing.expectEqual(@as(u32, 1), worker.events_in_flight);
    try registry.functionalEventDone(worker_id, worker.run_generation);
    try testing.expectEqual(@as(u32, 0), worker.events_in_flight);
}

test "an active worker with a message in flight is not replaced until the message is done" {
    var recorder: Recorder = .{ .allocator = testing.allocator };
    defer recorder.deinit();
    var registry = Registry.init(testing.allocator, recorder.effects(), 24);
    defer registry.deinit();
    const page = try addWindow(&registry, "https://example.com/page.html");
    const first = try installAndActivate(&recorder, &registry, page, "https://example.com/sw.js", "https://example.com/", "v1");
    try registry.runServiceWorker(registry.findWorker(first).?, false, .{ .other = 9 });

    // A second worker installs and asks to skip waiting.
    try registerJob(&registry, page, "https://example.com/sw2.js", "https://example.com/", 2);
    var plan = (try recorder.runQueuedJobs(&registry)).?;
    try answerFetch(&registry, &plan, "v2", true);
    const second = recorder.started.items[recorder.started.items.len - 1];
    try registry.workerEvaluated(second, true, true);
    try registry.lifecycleEventDone(recorder.lifecycle.items[recorder.lifecycle.items.len - 1].op, false);
    try registry.skipWaiting(second);
    const registration = registry.getRegistration("https://example.com", "https://example.com/").?;
    // Try Activate step 3: the active worker has a pending event.
    try testing.expectEqual(second, registration.waiting.?.id);
    try testing.expectEqual(first, registration.active.?.id);

    // Its end lets the waiting worker activate.
    try registry.functionalEventDone(first, registry.findWorker(first).?.run_generation);
    try testing.expectEqual(second, registration.active.?.id);
}

fn addClient(registry: *Registry, kind: reg.EnvironmentKind, origin: []const u8, url: []const u8, secure: bool) !*reg.Environment {
    return registry.addEnvironment(.{
        .kind = kind,
        .origin = origin,
        .creation_url = url,
        .secure_context = secure,
        .endpoint = &endpoint_dummy,
    });
}

test "matchAll's target clients: the worker's storage key, in creation order, controlled unless includeUncontrolled" {
    var recorder: Recorder = .{ .allocator = testing.allocator };
    defer recorder.deinit();
    var registry = Registry.init(testing.allocator, recorder.effects(), 25);
    defer registry.deinit();
    const page = try addWindow(&registry, "https://example.com/page.html");
    const frame = try addWindow(&registry, "https://example.com/frame.html");
    _ = try addClient(&registry, .window, "https://other.com", "https://other.com/page.html", true);
    _ = try addClient(&registry, .window, "https://example.com", "https://example.com/insecure.html", false);
    const worker_id = try installAndActivate(&recorder, &registry, page, "https://example.com/sw.js", "https://example.com/", "v1");
    const worker = registry.findWorker(worker_id).?;
    // The service worker's own global is an environment, and no client.
    _ = try addClient(&registry, .service_worker, "https://example.com", "https://example.com/sw.js", true);
    try registry.claim(worker_id);
    // The first client goes, a dedicated worker comes: creation order is
    // kept whatever the list's order.
    registry.removeEnvironment(page);
    const dedicated = try addClient(&registry, .dedicated_worker, "https://example.com", "https://example.com/worker.js", true);

    const controlled = try registry.matchAllClients(testing.allocator, worker, false);
    defer testing.allocator.free(controlled);
    try testing.expectEqual(@as(usize, 1), controlled.len);
    try testing.expectEqual(frame, controlled[0]);

    const all = try registry.matchAllClients(testing.allocator, worker, true);
    defer testing.allocator.free(all);
    try testing.expectEqual(@as(usize, 2), all.len);
    try testing.expectEqual(frame, all[0]);
    try testing.expectEqual(dedicated, all[1]);
}

test "get(id) finds a client of the worker's storage key by its id, and nothing else" {
    var recorder: Recorder = .{ .allocator = testing.allocator };
    defer recorder.deinit();
    var registry = Registry.init(testing.allocator, recorder.effects(), 26);
    defer registry.deinit();
    const page = try addWindow(&registry, "https://example.com/page.html");
    const other = try addClient(&registry, .window, "https://other.com", "https://other.com/page.html", true);
    const worker_id = try installAndActivate(&recorder, &registry, page, "https://example.com/sw.js", "https://example.com/", "v1");
    const worker = registry.findWorker(worker_id).?;
    const own_global = try addClient(&registry, .service_worker, "https://example.com", "https://example.com/sw.js", true);

    try testing.expectEqual(page, registry.getClient(worker, &page.client_id).?);
    try testing.expect(registry.getClient(worker, &other.client_id) == null);
    try testing.expect(registry.getClient(worker, &own_global.client_id) == null);
    try testing.expect(registry.getClient(worker, "not-an-id") == null);
}

// ============================================================================
// Clients at creation, and Handle Fetch's decision (batch 3)
// ============================================================================

const page_reserve: reg.Registry.ReserveInit = .{
    .kind = .window,
    .origin = "https://example.com",
    .creation_url = "https://example.com/frame.html",
};

test "a reserved client is no client until it is adopted: not execution ready, told nothing, not claimed or matched" {
    var recorder: Recorder = .{ .allocator = testing.allocator };
    defer recorder.deinit();
    var registry = Registry.init(testing.allocator, recorder.effects(), 31);
    defer registry.deinit();
    const page = try addWindow(&registry, "https://example.com/page.html");
    const worker_id = try installAndActivate(&recorder, &registry, page, "https://example.com/sw.js", "https://example.com/", "v1");
    const worker = registry.findWorker(worker_id).?;

    const reserved = try registry.reserveEnvironment(page_reserve);
    try testing.expect(!reserved.execution_ready);
    try testing.expect(reserved.endpoint == null);
    // Its id is a client id (a fetch event's resultingClientId names it).
    try testing.expectEqual(reserved, registry.findClient(&reserved.client_id).?);
    // claim() skips it, and so does matchAll(): it is not execution ready.
    try registry.claim(worker_id);
    try testing.expect(reserved.active_worker == null);
    const all = try registry.matchAllClients(testing.allocator, worker, true);
    defer testing.allocator.free(all);
    for (all) |client| try testing.expect(client != reserved);
    // Nothing is posted to an environment with no realm: claim() told only
    // the page - its new controller, activated.
    const expected_change = try std.fmt.allocPrint(testing.allocator, "1: controllerchange {d} activated", .{worker_id});
    defer testing.allocator.free(expected_change);
    try recorder.expectLog(&.{expected_change});
}

test "Handle Fetch for a navigation: Match, then the reserved client is made and controlled (step 9.8) - not for a report" {
    var recorder: Recorder = .{ .allocator = testing.allocator };
    defer recorder.deinit();
    var registry = Registry.init(testing.allocator, recorder.effects(), 32);
    defer registry.deinit();
    const page = try addWindow(&registry, "https://example.com/page.html");

    // No registration: null, and no reserved environment is made.
    try testing.expect((try registry.handleFetchNonSubresource(.{ .url = "https://example.com/scope/frame.html", .reserve = page_reserve })) == null);
    const environments_before = registry.environments.items.len;

    const worker_id = try installAndActivate(&recorder, &registry, page, "https://example.com/sw.js", "https://example.com/scope/", "v1");
    // Out of scope: null.
    try testing.expect((try registry.handleFetchNonSubresource(.{ .url = "https://example.com/other.html", .reserve = page_reserve })) == null);
    try testing.expectEqual(environments_before, registry.environments.items.len);

    const matched = (try registry.handleFetchNonSubresource(.{ .url = "https://example.com/scope/frame.html", .reserve = page_reserve })).?;
    try testing.expectEqual(worker_id, matched.worker.id);
    // A non-subresource request always soft-updates (step 12).
    try testing.expect(matched.soft_update);
    const reserved = matched.reserved.?;
    try testing.expect(!reserved.execution_ready);
    try testing.expectEqual(worker_id, reserved.active_worker.?.id);

    // Given the reserved environment again (another hop), it is reused.
    const again = (try registry.handleFetchNonSubresource(.{ .url = "https://example.com/scope/frame.html", .reserve = page_reserve, .reserved = reserved })).?;
    try testing.expectEqual(reserved, again.reserved.?);

    // A report's reserved client is not controlled (step 9.8).
    const report = (try registry.handleFetchNonSubresource(.{ .url = "https://example.com/scope/r", .reserve = page_reserve, .destination_is_report = true })).?;
    try testing.expectEqual(worker_id, report.worker.id);
    if (report.reserved) |r| try testing.expect(r.active_worker == null);
}

test "Handle Fetch for a subresource: the client's active worker, soft update only when stale" {
    var recorder: Recorder = .{ .allocator = testing.allocator };
    defer recorder.deinit();
    var registry = Registry.init(testing.allocator, recorder.effects(), 33);
    defer registry.deinit();
    const page = try addWindow(&registry, "https://example.com/page.html");
    const worker_id = try installAndActivate(&recorder, &registry, page, "https://example.com/sw.js", "https://example.com/", "v1");

    // Not controlled: null (step 10.2).
    try testing.expect(registry.handleFetchSubresource(page) == null);
    try registry.claim(worker_id);
    const matched = registry.handleFetchSubresource(page).?;
    try testing.expectEqual(worker_id, matched.worker.id);
    try testing.expect(!matched.soft_update);
    // Stale: more than 86400 s since the last update check.
    const registration = registry.getRegistration("https://example.com", "https://example.com/").?;
    registration.last_update_check_time = recorder.now - 86_400_001;
    try testing.expect(registry.handleFetchSubresource(page).?.soft_update);
}

test "adopting a reserved client keeps its id and its controller; discarding one removes it" {
    var recorder: Recorder = .{ .allocator = testing.allocator };
    defer recorder.deinit();
    var registry = Registry.init(testing.allocator, recorder.effects(), 34);
    defer registry.deinit();
    const page = try addWindow(&registry, "https://example.com/page.html");
    const worker_id = try installAndActivate(&recorder, &registry, page, "https://example.com/sw.js", "https://example.com/", "v1");
    const worker = registry.findWorker(worker_id).?;

    const matched = (try registry.handleFetchNonSubresource(.{ .url = "https://example.com/frame.html", .reserve = page_reserve })).?;
    const reserved = matched.reserved.?;
    const id = reserved.client_id;
    try registry.adoptEnvironment(reserved, .{
        .endpoint = &endpoint_dummy,
        .creation_url = "https://example.com/frame.html?final",
        .frame_type = .nested,
    });
    try testing.expect(reserved.execution_ready);
    try testing.expect(reserved.endpoint != null);
    try testing.expectEqualStrings(&id, &reserved.client_id);
    try testing.expectEqualStrings("https://example.com/frame.html?final", reserved.creation_url);
    try testing.expectEqual(reserved.frame_type, .nested);
    try testing.expectEqual(worker, reserved.active_worker.?);
    const controlled = try registry.matchAllClients(testing.allocator, worker, false);
    defer testing.allocator.free(controlled);
    try testing.expectEqual(@as(usize, 1), controlled.len);

    // Another navigation's reserved client is discarded: it is gone.
    const other = (try registry.handleFetchNonSubresource(.{ .url = "https://example.com/frame2.html", .reserve = page_reserve })).?.reserved.?;
    const other_id = other.client_id;
    registry.removeEnvironment(other);
    try testing.expect(registry.findClient(&other_id) == null);
}

test "a fetch for an activating worker waits until it is activated; one whose worker goes redundant fails" {
    var recorder: Recorder = .{ .allocator = testing.allocator };
    defer recorder.deinit();
    var registry = Registry.init(testing.allocator, recorder.effects(), 35);
    defer registry.deinit();
    const page = try addWindow(&registry, "https://example.com/page.html");
    try registerJob(&registry, page, "https://example.com/sw.js", "https://example.com/", 1);
    var plan = (try recorder.runQueuedJobs(&registry)).?;
    try answerFetch(&registry, &plan, "v1", true);
    const worker_id = recorder.started.items[recorder.started.items.len - 1];
    try registry.workerEvaluated(worker_id, true, true);
    // The install event ends: Activate runs, and the worker is activating
    // until its activate event's lifetime ends.
    try registry.lifecycleEventDone(recorder.lifecycle.items[recorder.lifecycle.items.len - 1].op, false);
    const worker = registry.findWorker(worker_id).?;
    try testing.expectEqual(reg.WorkerState.activating, worker.state);

    // Create Fetch Event and Dispatch step 15: wait for "activated".
    try registry.runServiceWorkerForFetch(worker, .{ .other = 40 });
    try testing.expectEqual(@as(usize, 0), recorder.answered.items.len);
    try registry.lifecycleEventDone(recorder.lifecycle.items[recorder.lifecycle.items.len - 1].op, false);
    try testing.expectEqual(reg.WorkerState.activated, worker.state);
    try testing.expectEqual(@as(usize, 1), recorder.answered.items.len);
    try testing.expectEqual(@as(u64, 40), recorder.answered.items[0].waiter);
    try testing.expect(recorder.answered.items[0].ok);
    try registry.functionalEventDone(worker_id, worker.run_generation);

    // An activated worker answers at once.
    try registry.runServiceWorkerForFetch(worker, .{ .other = 41 });
    try testing.expectEqual(@as(usize, 2), recorder.answered.items.len);
    try registry.functionalEventDone(worker_id, worker.run_generation);

    // A second worker, activating, is replaced before it activates: the
    // fetch waiting on it fails.
    try registerJob(&registry, page, "https://example.com/sw2.js", "https://example.com/", 2);
    var plan2 = (try recorder.runQueuedJobs(&registry)).?;
    try answerFetch(&registry, &plan2, "v2", true);
    const second_id = recorder.started.items[recorder.started.items.len - 1];
    try registry.workerEvaluated(second_id, true, true);
    try registry.lifecycleEventDone(recorder.lifecycle.items[recorder.lifecycle.items.len - 1].op, false);
    try registry.skipWaiting(second_id);
    const second = registry.findWorker(second_id).?;
    try testing.expectEqual(reg.WorkerState.activating, second.state);
    try registry.runServiceWorkerForFetch(second, .{ .other = 42 });
    try testing.expectEqual(@as(usize, 2), recorder.answered.items.len);
    // It goes redundant (as Activate step 2 or Clear Registration make a
    // worker): the fetch waiting for it fails.
    registry.updateWorkerState(second, .redundant);
    try testing.expectEqual(@as(usize, 3), recorder.answered.items.len);
    try testing.expect(!recorder.answered.items[2].ok);
}

// ----------------------------------------------------------------------
// Clear-Site-Data: "storage" unregisters an origin's registrations at once
// (Registry.clearOrigin; Chrome DeleteForStorageKey and WebKit
// SWServer::clearInternal - see the registry for the evidence).
// ----------------------------------------------------------------------

fn dropLog(recorder: *Recorder) void {
    for (recorder.log.items) |line| testing.allocator.free(line);
    recorder.log.clearRetainingCapacity();
}

fn logHas(recorder: *const Recorder, comptime fmt: []const u8, args: anytype) !bool {
    const wanted = try std.fmt.allocPrint(testing.allocator, fmt, args);
    defer testing.allocator.free(wanted);
    for (recorder.log.items) |line| if (std.mem.eql(u8, line, wanted)) return true;
    return false;
}

fn terminatedAll(recorder: *const Recorder, ids: []const u64) bool {
    for (ids) |id| {
        const found = for (recorder.terminated.items) |t| {
            if (t == id) break true;
        } else false;
        if (!found) return false;
    }
    return true;
}

fn expectNoRegistrations(registry: *Registry, origin: []const u8) !void {
    const listed = try registry.registrationsOf(testing.allocator, origin);
    defer testing.allocator.free(listed);
    try testing.expectEqual(@as(usize, 0), listed.len);
}

test "Clear-Site-Data: an activated registration with an update waiting and a controlled client is cleared at once" {
    var recorder: Recorder = .{ .allocator = testing.allocator };
    defer recorder.deinit();
    var registry = Registry.init(testing.allocator, recorder.effects(), 40);
    defer registry.deinit();
    const page = try addWindow(&registry, "https://example.com/page.html");
    const other = try addClient(&registry, .window, "https://other.com", "https://other.com/page.html", true);
    const first = try installAndActivate(&recorder, &registry, page, "https://example.com/sw.js", "https://example.com/", "v1");
    try registry.claim(first);
    // Another origin's registration is not touched.
    const other_job = try registry.createJob(.{
        .job_type = .register,
        .storage_key = "https://other.com",
        .scope_url = "https://other.com/",
        .script_url = "https://other.com/sw.js",
        .client = .{ .environment = other.id, .promise = 9 },
        .referrer = other.creation_url,
    });
    try registry.scheduleJob(other_job);
    var other_plan = (try recorder.runQueuedJobs(&registry)).?;
    try answerFetch(&registry, &other_plan, "o1", true);
    const kept = recorder.started.items[recorder.started.items.len - 1];
    try registry.workerEvaluated(kept, true, true);
    try registry.lifecycleEventDone(recorder.lifecycle.items[recorder.lifecycle.items.len - 1].op, false);
    try registry.lifecycleEventDone(recorder.lifecycle.items[recorder.lifecycle.items.len - 1].op, false);
    // An update installs and waits for the controlled page.
    try registerJob(&registry, page, "https://example.com/sw2.js", "https://example.com/", 2);
    var plan = (try recorder.runQueuedJobs(&registry)).?;
    try answerFetch(&registry, &plan, "v2", true);
    const second = recorder.started.items[recorder.started.items.len - 1];
    try registry.workerEvaluated(second, true, true);
    try registry.lifecycleEventDone(recorder.lifecycle.items[recorder.lifecycle.items.len - 1].op, false);
    const registration = registry.getRegistration("https://example.com", "https://example.com/").?;
    try testing.expectEqual(second, registration.waiting.?.id);
    dropLog(&recorder);

    try registry.clearOrigin("https://example.com");

    // Gone from the map, both workers terminated and redundant, the slots
    // empty, and the page lost its controller (controllerchange to none).
    try testing.expect(registry.getRegistration("https://example.com", "https://example.com/") == null);
    try expectNoRegistrations(&registry, "https://example.com");
    try testing.expect(terminatedAll(&recorder, &.{ first, second }));
    try testing.expect(try logHas(&recorder, "{d}: worker {d} redundant", .{ page.id, first }));
    try testing.expect(try logHas(&recorder, "{d}: worker {d} redundant", .{ page.id, second }));
    try testing.expect(try logHas(&recorder, "{d}: waiting = 0", .{page.id}));
    try testing.expect(try logHas(&recorder, "{d}: active = 0", .{page.id}));
    try testing.expect(try logHas(&recorder, "{d}: controllerchange 0 none", .{page.id}));
    try testing.expect(page.active_worker == null);
    // The other origin's registration and worker are as they were.
    try testing.expect(registry.getRegistration("https://other.com", "https://other.com/") != null);
    try testing.expect(!terminatedAll(&recorder, &.{kept}));

    // The threads' ends free the workers, and with them the registration.
    try registry.workerEnded(first);
    try registry.workerEnded(second);
    try testing.expect(registry.findWorker(first) == null);
    try testing.expect(registry.findWorker(second) == null);
    try testing.expectEqual(@as(usize, 0), registry.detached.items.len);
}

test "Clear-Site-Data: an unregistered registration waiting for its controlled client is cleared at once" {
    var recorder: Recorder = .{ .allocator = testing.allocator };
    defer recorder.deinit();
    var registry = Registry.init(testing.allocator, recorder.effects(), 41);
    defer registry.deinit();
    const page = try addWindow(&registry, "https://example.com/page.html");
    const worker = try installAndActivate(&recorder, &registry, page, "https://example.com/sw.js", "https://example.com/", "v1");
    try registry.claim(worker);
    const job = try registry.createJob(.{
        .job_type = .unregister,
        .storage_key = "https://example.com",
        .scope_url = "https://example.com/",
        .client = .{ .environment = page.id, .promise = 2 },
        .referrer = page.creation_url,
    });
    try registry.scheduleJob(job);
    try testing.expect((try recorder.runQueuedJobs(&registry)) == null);
    // Unregister waits: the page still uses it.
    try testing.expectEqual(worker, page.active_worker.?.id);
    try testing.expect(!terminatedAll(&recorder, &.{worker}));
    dropLog(&recorder);

    try registry.clearOrigin("https://example.com");
    try testing.expect(terminatedAll(&recorder, &.{worker}));
    try testing.expect(try logHas(&recorder, "{d}: worker {d} redundant", .{ page.id, worker }));
    try testing.expect(try logHas(&recorder, "{d}: controllerchange 0 none", .{page.id}));
    try testing.expect(page.active_worker == null);
    try registry.workerEnded(worker);
    try testing.expect(registry.findWorker(worker) == null);
    try testing.expectEqual(@as(usize, 0), registry.detached.items.len);
}

test "Clear-Site-Data: a register job waiting for its fetch is rejected with AbortError and finishes; a queued one is removed" {
    var recorder: Recorder = .{ .allocator = testing.allocator };
    defer recorder.deinit();
    var registry = Registry.init(testing.allocator, recorder.effects(), 42);
    defer registry.deinit();
    const page = try addWindow(&registry, "https://example.com/page.html");
    try registerJob(&registry, page, "https://example.com/sw.js", "https://example.com/s/", 1);
    var plan = (try recorder.runQueuedJobs(&registry)).?;
    // A second, different job queues behind it.
    try registerJob(&registry, page, "https://example.com/other.js", "https://example.com/s/", 2);
    dropLog(&recorder);

    try registry.clearOrigin("https://example.com");
    try recorder.expectLog(&.{ "1: reject abort_error", "1: reject abort_error" });
    try expectNoRegistrations(&registry, "https://example.com");

    // The fetch answers: the job finishes, nothing is installed.
    try answerFetch(&registry, &plan, "x", true);
    try testing.expectEqual(@as(usize, 0), recorder.started.items.len);
    try recorder.expectLog(&.{});
    // The queue is empty: a new job runs at once.
    try registerJob(&registry, page, "https://example.com/sw.js", "https://example.com/s/", 3);
    var again = (try recorder.runQueuedJobs(&registry)).?;
    again.deinit(testing.allocator);
}

test "Clear-Site-Data: a register job whose worker is still being parsed is aborted, and the worker terminated" {
    var recorder: Recorder = .{ .allocator = testing.allocator };
    defer recorder.deinit();
    var registry = Registry.init(testing.allocator, recorder.effects(), 43);
    defer registry.deinit();
    const page = try addWindow(&registry, "https://example.com/page.html");
    try registerJob(&registry, page, "https://example.com/loop.js", "https://example.com/s/", 1);
    var plan = (try recorder.runQueuedJobs(&registry)).?;
    try answerFetch(&registry, &plan, "while (true) {}", true);
    // Update step 15: the worker runs its script (an infinite loop).
    const worker = recorder.started.items[0];
    dropLog(&recorder);

    try registry.clearOrigin("https://example.com");
    try recorder.expectLog(&.{"1: reject abort_error"});
    try testing.expect(terminatedAll(&recorder, &.{worker}));
    try expectNoRegistrations(&registry, "https://example.com");

    // Its end answers Run Service Worker with failure: the job finishes.
    try registry.workerEnded(worker);
    try testing.expect(registry.findWorker(worker) == null);
    try recorder.expectLog(&.{});
    try testing.expectEqual(@as(usize, 0), registry.detached.items.len);
}

test "Clear-Site-Data: a worker that finishes evaluating after the clear is not installed" {
    var recorder: Recorder = .{ .allocator = testing.allocator };
    defer recorder.deinit();
    var registry = Registry.init(testing.allocator, recorder.effects(), 44);
    defer registry.deinit();
    const page = try addWindow(&registry, "https://example.com/page.html");
    try registerJob(&registry, page, "https://example.com/sw.js", "https://example.com/s/", 1);
    var plan = (try recorder.runQueuedJobs(&registry)).?;
    try answerFetch(&registry, &plan, "x", true);
    const worker = recorder.started.items[0];
    try registry.clearOrigin("https://example.com");
    dropLog(&recorder);

    // The evaluation's report was already on its way.
    try registry.workerEvaluated(worker, true, true);
    try recorder.expectLog(&.{});
    try testing.expectEqual(@as(usize, 0), recorder.lifecycle.items.len);
    try expectNoRegistrations(&registry, "https://example.com");
    try registry.workerEnded(worker);
    try testing.expect(registry.findWorker(worker) == null);
}

test "Clear-Site-Data: an installing worker whose install event never settles is made redundant; its job finishes" {
    var recorder: Recorder = .{ .allocator = testing.allocator };
    defer recorder.deinit();
    var registry = Registry.init(testing.allocator, recorder.effects(), 45);
    defer registry.deinit();
    const page = try addWindow(&registry, "https://example.com/page.html");
    try registerJob(&registry, page, "https://example.com/sw.js", "https://example.com/s/", 1);
    var plan = (try recorder.runQueuedJobs(&registry)).?;
    try answerFetch(&registry, &plan, "x", true);
    const worker = recorder.started.items[0];
    try registry.workerEvaluated(worker, true, true);
    // The install event is dispatched; its waitUntil() never settles.
    try testing.expectEqual(@as(usize, 1), recorder.lifecycle.items.len);
    dropLog(&recorder);

    try registry.clearOrigin("https://example.com");
    // The job promise was resolved at Install step 7: nothing to reject.
    try testing.expect(!try logHas(&recorder, "1: reject abort_error", .{}));
    try testing.expect(try logHas(&recorder, "1: installing = 0", .{}));
    try testing.expect(try logHas(&recorder, "1: worker {d} redundant", .{worker}));
    try testing.expect(terminatedAll(&recorder, &.{worker}));

    // The worker's end ends the install event: the job finishes.
    try registry.workerEnded(worker);
    try testing.expect(registry.findWorker(worker) == null);
    try testing.expectEqual(@as(usize, 0), registry.installs.items.len);
    // A new job for the scope runs at once.
    try registerJob(&registry, page, "https://example.com/sw.js", "https://example.com/s/", 2);
    var again = (try recorder.runQueuedJobs(&registry)).?;
    again.deinit(testing.allocator);
}

test "Clear-Site-Data: an activating worker whose activate event never settles is made redundant" {
    var recorder: Recorder = .{ .allocator = testing.allocator };
    defer recorder.deinit();
    var registry = Registry.init(testing.allocator, recorder.effects(), 46);
    defer registry.deinit();
    const page = try addWindow(&registry, "https://example.com/page.html");
    try registerJob(&registry, page, "https://example.com/sw.js", "https://example.com/s/", 1);
    var plan = (try recorder.runQueuedJobs(&registry)).?;
    try answerFetch(&registry, &plan, "x", true);
    const worker = recorder.started.items[0];
    try registry.workerEvaluated(worker, true, true);
    try registry.lifecycleEventDone(recorder.lifecycle.items[0].op, false);
    try testing.expectEqual(reg.WorkerState.activating, registry.findWorker(worker).?.state);
    dropLog(&recorder);

    try registry.clearOrigin("https://example.com");
    try testing.expect(try logHas(&recorder, "1: worker {d} redundant", .{worker}));
    try testing.expect(try logHas(&recorder, "1: active = 0", .{}));
    try testing.expect(terminatedAll(&recorder, &.{worker}));
    try registry.workerEnded(worker);
    try testing.expect(registry.findWorker(worker) == null);
    try testing.expectEqual(@as(usize, 0), registry.activates.items.len);
    try expectNoRegistrations(&registry, "https://example.com");
}

test "Clear-Site-Data: a queued update job that has not started is rejected and does not run" {
    var recorder: Recorder = .{ .allocator = testing.allocator };
    defer recorder.deinit();
    var registry = Registry.init(testing.allocator, recorder.effects(), 47);
    defer registry.deinit();
    const page = try addWindow(&registry, "https://example.com/page.html");
    const worker = try installAndActivate(&recorder, &registry, page, "https://example.com/sw.js", "https://example.com/", "v1");
    const job = try registry.createJob(.{
        .job_type = .update,
        .storage_key = "https://example.com",
        .scope_url = "https://example.com/",
        .script_url = "https://example.com/sw.js",
        .client = .{ .environment = page.id, .promise = 5 },
        .referrer = page.creation_url,
    });
    try registry.scheduleJob(job);
    // Its Run Job task is queued, not yet run.
    try testing.expectEqual(@as(usize, 1), recorder.run_jobs.items.len);
    dropLog(&recorder);

    try registry.clearOrigin("https://example.com");
    try testing.expect(try logHas(&recorder, "1: reject abort_error", .{}));
    // Its task runs: the job finishes without fetching.
    try testing.expect((try recorder.runQueuedJobs(&registry)) == null);
    try registry.workerEnded(worker);
    try testing.expect(registry.findWorker(worker) == null);
}

// ----------------------------------------------------------------------
// Cookie Store: a registration's cookie change subscription list (2.3)
// ----------------------------------------------------------------------

const ChangeSubscription = reg.ChangeSubscription;

test "subscribe appends a cookie change subscription unless the list has an equal one; unsubscribe removes the equal one" {
    var recorder: Recorder = .{ .allocator = testing.allocator };
    defer recorder.deinit();
    var registry = Registry.init(testing.allocator, recorder.effects(), 36);
    defer registry.deinit();
    const page = try addWindow(&registry, "https://example.com/page.html");
    _ = try installAndActivate(&recorder, &registry, page, "https://example.com/sw.js", "https://example.com/", "x");
    const registration = registry.getRegistration("https://example.com", "https://example.com/").?;
    try testing.expectEqual(@as(usize, 0), registration.cookie_subscriptions.items.len);
    try testing.expectEqual(@as(u32, 0), registry.cookie_subscribed);

    const named: ChangeSubscription = .{ .name = "session", .url = "https://example.com/" };
    const any: ChangeSubscription = .{ .name = null, .url = "https://example.com/" };
    try registry.subscribeCookieChange(registration, named);
    try registry.subscribeCookieChange(registration, named);
    try testing.expectEqual(@as(usize, 1), registration.cookie_subscriptions.items.len);
    try testing.expectEqual(@as(u32, 1), registry.cookie_subscribed);
    // A null name is not the empty name, nor any other.
    try registry.subscribeCookieChange(registration, any);
    try registry.subscribeCookieChange(registration, .{ .name = "", .url = "https://example.com/" });
    try testing.expectEqual(@as(usize, 3), registration.cookie_subscriptions.items.len);
    try testing.expectEqualStrings("session", registration.cookie_subscriptions.items[0].name.?);
    try testing.expect(registration.cookie_subscriptions.items[1].name == null);
    // The list keeps its own copies.
    try testing.expect(registration.cookie_subscriptions.items[0].name.?.ptr != named.name.?.ptr);

    registry.unsubscribeCookieChange(registration, named);
    registry.unsubscribeCookieChange(registration, named);
    registry.unsubscribeCookieChange(registration, .{ .name = null, .url = "https://example.com/other" });
    try testing.expectEqual(@as(usize, 2), registration.cookie_subscriptions.items.len);
    try testing.expectEqual(@as(u32, 1), registry.cookie_subscribed);
    registry.unsubscribeCookieChange(registration, any);
    registry.unsubscribeCookieChange(registration, .{ .name = "", .url = "https://example.com/" });
    try testing.expectEqual(@as(usize, 0), registration.cookie_subscriptions.items.len);
    try testing.expectEqual(@as(u32, 0), registry.cookie_subscribed);
}

test "a registration's cookie change subscriptions persist across an update and go with its unregistration" {
    var recorder: Recorder = .{ .allocator = testing.allocator };
    defer recorder.deinit();
    var registry = Registry.init(testing.allocator, recorder.effects(), 37);
    defer registry.deinit();
    const page = try addWindow(&registry, "https://example.com/page.html");
    const first = try installAndActivate(&recorder, &registry, page, "https://example.com/sw.js", "https://example.com/", "v1");
    const registration = registry.getRegistration("https://example.com", "https://example.com/").?;
    try registry.subscribeCookieChange(registration, .{ .name = "session", .url = "https://example.com/" });

    // An update installs and activates a new worker in the same registration.
    const second = try installAndActivate(&recorder, &registry, page, "https://example.com/sw2.js", "https://example.com/", "v2");
    try testing.expect(first != second);
    try testing.expectEqual(registration, registry.getRegistration("https://example.com", "https://example.com/").?);
    try testing.expectEqual(second, registration.active.?.id);
    try testing.expectEqual(@as(usize, 1), registration.cookie_subscriptions.items.len);
    try testing.expectEqual(@as(u32, 1), registry.cookie_subscribed);

    // Unregistered: it leaves the map, and its list with it.
    const job = try registry.createJob(.{
        .job_type = .unregister,
        .storage_key = "https://example.com",
        .scope_url = "https://example.com/",
        .client = .{ .environment = page.id, .promise = 9 },
        .referrer = page.creation_url,
    });
    try registry.scheduleJob(job);
    try testing.expect((try recorder.runQueuedJobs(&registry)) == null);
    try testing.expect(registry.getRegistration("https://example.com", "https://example.com/") == null);
    try testing.expectEqual(@as(u32, 0), registry.cookie_subscribed);

    // A new registration of the same scope starts with an empty list.
    _ = try installAndActivate(&recorder, &registry, page, "https://example.com/sw.js", "https://example.com/", "v3");
    const fresh = registry.getRegistration("https://example.com", "https://example.com/").?;
    try testing.expectEqual(@as(usize, 0), fresh.cookie_subscriptions.items.len);
}

// ----------------------------------------------------------------------
// Registrations partitioned by storage key (lane sw1-b11)
// ----------------------------------------------------------------------

/// One origin's storage keys (storage.StorageKey.serialize's form): as a
/// first-party page has it, and framed by a page of another site.
const first_party_key = "https://example.com https://example.com 0";
const third_party_key = "https://example.com https://other.test 1";

fn addKeyedWindow(registry: *Registry, url: []const u8, storage_key: []const u8) !*reg.Environment {
    return registry.addEnvironment(.{
        .kind = .window,
        .origin = "https://example.com",
        .storage_key = storage_key,
        .creation_url = url,
        .endpoint = &endpoint_dummy,
    });
}

fn registerKeyedJob(registry: *Registry, client: *reg.Environment, script: []const u8, scope_url: []const u8, promise: u64) !void {
    try registry.scheduleJob(try registry.createJob(.{
        .job_type = .register,
        .storage_key = client.storage_key,
        .scope_url = scope_url,
        .script_url = script,
        .client = .{ .environment = client.id, .promise = promise },
        .referrer = client.creation_url,
    }));
}

/// Run every queued Run Job task, answering each fetch with `body` and each
/// started worker's evaluation and lifecycle events, until nothing is left.
fn runAllJobs(recorder: *Recorder, registry: *Registry, body: []const u8) !void {
    var answered_starts: usize = 0;
    var answered_events: usize = 0;
    var turns: usize = 0;
    while (turns < 64) : (turns += 1) {
        var progressed = false;
        while (recorder.run_jobs.items.len > 0) {
            const key = recorder.run_jobs.orderedRemove(0);
            defer recorder.allocator.free(key);
            if (try registry.runJob(key)) |plan| {
                var owned = plan;
                try answerFetch(registry, &owned, body, true);
            }
            progressed = true;
        }
        while (answered_starts < recorder.started.items.len) : (answered_starts += 1) {
            try registry.workerEvaluated(recorder.started.items[answered_starts], true, true);
            progressed = true;
        }
        while (answered_events < recorder.lifecycle.items.len) : (answered_events += 1) {
            try registry.lifecycleEventDone(recorder.lifecycle.items[answered_events].op, false);
            progressed = true;
        }
        if (!progressed) return;
    }
    return error.JobsNeverSettled;
}

test "a third-party frame's register() and a first-party page's equal one, run together, make two registrations" {
    var recorder: Recorder = .{ .allocator = testing.allocator };
    defer recorder.deinit();
    var registry = Registry.init(testing.allocator, recorder.effects(), 31);
    defer registry.deinit();
    const page = try addKeyedWindow(&registry, "https://example.com/page.html", first_party_key);
    const frame = try addKeyedWindow(&registry, "https://example.com/frame.html", third_party_key);
    // Scheduled back to back, before either runs: equal but for the storage
    // key. Neither joins the other (Chromium's job coordinator keeps a queue
    // per scope AND storage key).
    try registerKeyedJob(&registry, page, "https://example.com/sw.js", "https://example.com/", 1);
    try registerKeyedJob(&registry, frame, "https://example.com/sw.js", "https://example.com/", 2);
    try runAllJobs(&recorder, &registry, "x");

    const first = registry.getRegistration(first_party_key, "https://example.com/") orelse return error.NoFirstPartyRegistration;
    const third = registry.getRegistration(third_party_key, "https://example.com/") orelse return error.NoThirdPartyRegistration;
    try testing.expect(first != third);
    try testing.expect(first.active != null and third.active != null);
    try testing.expect(first.active.? != third.active.?);
    // Each partition matches its own.
    try testing.expectEqual(first, registry.matchRegistration(first_party_key, "https://example.com/page.html").?);
    try testing.expectEqual(third, registry.matchRegistration(third_party_key, "https://example.com/frame.html").?);
    const listed = try registry.registrationsOf(testing.allocator, third_party_key);
    defer testing.allocator.free(listed);
    try testing.expectEqual(@as(usize, 1), listed.len);
    try testing.expectEqual(third, listed[0]);
}

test "claim() and matchAll() see only the clients of the worker's storage key" {
    var recorder: Recorder = .{ .allocator = testing.allocator };
    defer recorder.deinit();
    var registry = Registry.init(testing.allocator, recorder.effects(), 32);
    defer registry.deinit();
    const page = try addKeyedWindow(&registry, "https://example.com/page.html", first_party_key);
    const frame = try addKeyedWindow(&registry, "https://example.com/frame.html", third_party_key);
    try registerKeyedJob(&registry, frame, "https://example.com/sw.js", "https://example.com/", 1);
    try runAllJobs(&recorder, &registry, "x");
    const third = registry.getRegistration(third_party_key, "https://example.com/") orelse return error.NoThirdPartyRegistration;
    const worker = third.active.?;
    // No first-party registration came of it.
    try testing.expect(registry.getRegistration(first_party_key, "https://example.com/") == null);
    try testing.expect(registry.matchRegistration(first_party_key, "https://example.com/page.html") == null);

    for (recorder.log.items) |line| testing.allocator.free(line);
    recorder.log.clearRetainingCapacity();
    try registry.claim(worker.id);
    try testing.expect(page.active_worker == null);
    try testing.expectEqual(worker, frame.active_worker.?);
    const changed = try std.fmt.allocPrint(testing.allocator, "{d}: controllerchange {d} activated", .{ frame.id, worker.id });
    defer testing.allocator.free(changed);
    try recorder.expectLog(&.{changed});

    const clients = try registry.matchAllClients(testing.allocator, worker, true);
    defer testing.allocator.free(clients);
    try testing.expectEqual(@as(usize, 1), clients.len);
    try testing.expectEqual(frame, clients[0]);
    try testing.expect(registry.getClient(worker, &page.client_id) == null);
    try testing.expectEqual(frame, registry.getClient(worker, &frame.client_id).?);
}
