//! Browsers that together outgrow the process's one JavaScript heap
//! reservation crash one by one - each the Browser whose growth the
//! reservation could not hold - and the process, and every other Browser,
//! live on (GH #422, lane oom422).
//!
//! Every Browser's isolate lives in V8's one 4 GiB pointer-compression cage.
//! Before the cage budget, four Browsers each holding 1 GiB - each under its
//! own 1400 MiB ceiling - ended the process at the fourth: "Fatal JavaScript
//! out of memory: CALL_AND_RETRY_LAST" (the lane's evidence, Linux and
//! macOS, 3 of 3 runs each). Now each agent's ceiling is a grant from one
//! budget for the cage (src/runtime/engines/v8/cage_budget.zig): a Browser
//! the budget cannot hold crashes as at its own limit (GH #418, Inspector.
//! targetCrashed for DevTools), or cannot start at all.
//!
//! The test runs the budget at 448 MiB through the test build's hook
//! ([ruling oom422-2]) and restores it: the production budget is 3,824 MiB,
//! and filling it would commit 4 GiB on a shared host.
//!
//! Each Browser has its own leak-checking allocator (tests/AGENTS.md: a race
//! between Browsers gives each its own).

const std = @import("std");
const give_up = @import("give_up");
const testing = std.testing;
const browser_mod = @import("browser");
const Browser = browser_mod.Browser;
const BrowserHost = browser_mod.BrowserHost;
const platform = @import("platform");

const LeakChecked = @import("root").poisoning.DebugAllocator(.{ .thread_safe = true, .stack_trace_frames = 0 });

/// The test build's hook (cage_budget.zig): the budget's capacity (0: the
/// production one), what is granted, and the nudges sent so far.
extern fn crane_test_set_cage_budget_capacity(bytes: usize) usize;
extern fn crane_test_cage_budget_granted() usize;
extern fn crane_test_cage_budget_nudges() usize;

const mb = 1024 * 1024;
/// The budget the test runs at: room for two Browsers that hold `fill_mb`
/// each, a bystander, and little more.
const capacity = 448 * mb;
/// What each of the other Browsers keeps.
const fill_mb = 150;
/// The Browsers that try to keep `fill_mb`.
const fillers = 4;
/// How long one Browser's fill may take to end, at most.
const fill_deadline_ms: u64 = 60_000;

/// What became of a Browser that tried to keep `fill_mb`.
const Outcome = enum { filled, crashed, refused };

fn firstTab(host: *BrowserHost, allocator: std.mem.Allocator) !Browser.TabId {
    const tabs = try host.listTabs(allocator);
    defer Browser.freeTabs(allocator, tabs);
    return tabs[0].id;
}

/// The bystander's step: a page loaded and a script answered - every time.
fn bystanderStep(host: *BrowserHost, allocator: std.mem.Allocator, tab: Browser.TabId, n: usize) !void {
    var buffer: [128]u8 = undefined;
    const url = try std.fmt.bufPrint(&buffer, "data:text/html,<title>b{d}</title><p>bystander", .{n});
    const committed = try host.navigate(allocator, tab, url, .{ .wait = .complete, .timeout_ms = give_up.hostCall(give_up.default_ms) });
    allocator.free(committed);
    const result = try host.evaluate(allocator, tab, "document.title + ':' + [1, 2, 3].map((x) => x * 2).join()", .{}, give_up.hostCall(give_up.default_ms));
    defer result.deinit(allocator);
    var expected_buffer: [128]u8 = undefined;
    const expected = try std.fmt.bufPrint(&expected_buffer, "{{\"type\":\"string\",\"value\":\"b{d}:2,4,6\"}}", .{n});
    try testing.expectEqualStrings(expected, result.json);
}

/// A page that keeps `fill_mb` MiB of flat one-byte strings, 1 MiB each
/// (repeat makes a rope; charCodeAt flattens it), 16 per task, and says
/// "filled" in its title at the end.
fn fillPage(buffer: []u8) ![]const u8 {
    return std.fmt.bufPrint(buffer, "data:text/html,<title>filling</title><script>window.keep=[];function step(){{for(let i=0;i<16&&keep.length<{d};i++){{const s=String(10000000+keep.length).repeat(1<<17);s.charCodeAt(3);keep.push(s)}}if(keep.length<{d})setTimeout(step,0);else document.title='filled'}}step()</script>", .{ fill_mb, fill_mb });
}

/// Wait until the page's title is "filled" or its Browser has crashed; the
/// give-up limit only turns a hang into a failure (tests/support/give_up.zig).
fn waitFilled(host: *BrowserHost, allocator: std.mem.Allocator, tab: Browser.TabId) !Outcome {
    const deadline: give_up.Deadline = .start(fill_deadline_ms);
    while (!deadline.expired()) {
        if (host.crashReason()) |reason| {
            try testing.expectEqual(Browser.CrashReason.out_of_memory, reason);
            return .crashed;
        }
        if (host.evaluate(allocator, tab, "document.title", .{}, give_up.hostCall(give_up.default_ms))) |result| {
            defer result.deinit(allocator);
            if (std.mem.indexOf(u8, result.json, "\"filled\"") != null) return .filled;
        } else |_| {}
        platform.sleepThread(20 * std.time.ns_per_ms);
    }
    return error.FillNeitherEndedNorCrashed;
}

test "Browsers that together outgrow the shared JavaScript heap reservation crash one by one, never the process; a bystander Browser answers throughout" {
    const before = crane_test_cage_budget_granted();
    const previous = crane_test_set_cage_budget_capacity(before + capacity);
    defer _ = crane_test_set_cage_budget_capacity(previous);
    {
        var gpa_b: LeakChecked = .init;
        defer testing.expect(gpa_b.deinit() == .ok) catch @panic("leak in the bystander Browser");
        const alloc_b = gpa_b.allocator();
        const bystander = try BrowserHost.start(alloc_b, .{});
        defer bystander.stop();
        const tab_b = try firstTab(bystander, alloc_b);
        try bystanderStep(bystander, alloc_b, tab_b, 0);

        var gpas: [fillers]LeakChecked = @splat(LeakChecked.init);
        defer for (&gpas) |*gpa| testing.expect(gpa.deinit() == .ok) catch @panic("leak in a filling Browser");
        var hosts: [fillers]?*BrowserHost = @splat(null);
        defer for (hosts) |maybe| if (maybe) |host| host.stop();
        var outcomes: [fillers]Outcome = undefined;
        for (0..fillers) |i| {
            const allocator = gpas[i].allocator();
            const host = BrowserHost.start(allocator, .{}) catch |err| {
                // The budget could not give it a start: the agent was
                // refused (createAgent OutOfMemory, which a Browser's start
                // reports as V8InitFailed).
                try testing.expectEqual(error.V8InitFailed, err);
                outcomes[i] = .refused;
                try bystanderStep(bystander, alloc_b, tab_b, i + 1);
                continue;
            };
            hosts[i] = host;
            const tab = try firstTab(host, allocator);
            var buffer: [512]u8 = undefined;
            if (host.navigate(allocator, tab, try fillPage(&buffer), .{ .wait = .none })) |url| allocator.free(url) else |_| {}
            outcomes[i] = try waitFilled(host, allocator, tab);
            // The bystander answers after every one of them.
            try bystanderStep(bystander, alloc_b, tab_b, i + 1);
            try testing.expectEqual(@as(?Browser.CrashReason, null), bystander.crashReason());
        }
        // The first Browser fits; the budget cannot hold them all.
        try testing.expectEqual(Outcome.filled, outcomes[0]);
        var held: usize = 0;
        for (outcomes) |outcome| held += @intFromBool(outcome == .filled);
        try testing.expect(held < fillers);
        // Every Browser that filled still runs script and keeps what it kept.
        for (outcomes, hosts, 0..) |outcome, maybe, i| {
            if (outcome != .filled) continue;
            const host = maybe.?;
            const allocator = gpas[i].allocator();
            const tab = try firstTab(host, allocator);
            const result = try host.evaluate(allocator, tab, "keep.length", .{}, give_up.hostCall(give_up.default_ms));
            defer result.deinit(allocator);
            var expected_buffer: [64]u8 = undefined;
            try testing.expectEqualStrings(try std.fmt.bufPrint(&expected_buffer, "{{\"type\":\"number\",\"value\":{d}}}", .{fill_mb}), result.json);
        }
    }
    // Every Browser has ended: every grant came back.
    try testing.expectEqual(before, crane_test_cage_budget_granted());
}

test "more Browsers than their starts leave room for are admitted: a nudge has the idle ones give their starts back" {
    // The first Browser starts at half of the 160 MiB, each later one at an
    // eighth of what is free (at least the 6 MiB floor, with 6 MiB of young
    // generation): the seventh start finds the budget short. Its admission nudges the others - V8's moderate
    // memory-pressure notice - and waits; their collections give back what
    // their ceilings hold over their idle heaps ([ruling oom422-4]).
    const browsers = 8;
    const before = crane_test_cage_budget_granted();
    const nudges = crane_test_cage_budget_nudges();
    const previous = crane_test_set_cage_budget_capacity(before + 160 * mb);
    defer _ = crane_test_set_cage_budget_capacity(previous);
    {
        var gpas: [browsers]LeakChecked = @splat(LeakChecked.init);
        defer for (&gpas) |*gpa| testing.expect(gpa.deinit() == .ok) catch @panic("leak in an idle Browser");
        var hosts: [browsers]?*BrowserHost = @splat(null);
        defer for (hosts) |maybe| if (maybe) |host| host.stop();
        for (0..browsers) |i| {
            const allocator = gpas[i].allocator();
            const host = try BrowserHost.start(allocator, .{});
            hosts[i] = host;
            const tab = try firstTab(host, allocator);
            try bystanderStep(host, allocator, tab, i);
            try testing.expect(crane_test_cage_budget_granted() <= before + 160 * mb);
        }
        // The later starts were admitted through nudges.
        try testing.expect(crane_test_cage_budget_nudges() > nudges);
        // Every Browser still answers.
        for (hosts, 0..) |maybe, i| try bystanderStep(maybe.?, gpas[i].allocator(), try firstTab(maybe.?, gpas[i].allocator()), browsers + i);
    }
    try testing.expectEqual(before, crane_test_cage_budget_granted());
}
