//! The self-hosted runner's security rule, held: the repository is public,
//! and a GitHub Actions job on a self-hosted runner runs on linux-1 itself,
//! inside the home network. So a workflow with a job on the self-hosted
//! runner may start only from a push (to main) or by hand
//! (workflow_dispatch) - never from `pull_request` or `pull_request_target`,
//! whose code a fork writes (main's ruling, 2026-11-27, relaying the user's
//! CI decision). `zig build lint-workflows` (part of `zig build test`) reads
//! every .github/workflows/*.yml and fails on a workflow that names the
//! self-hosted runner and has any trigger but those two.
//!
//! The second rule: a job on the self-hosted runner shares linux-1 with the
//! pool's builds and its timed windows (WPT A/Bs, cost pairs), so it holds a
//! pool build slot - the same host state crane-remote.sh's jobs claim
//! (tools/release/pool_slot.zig) - before anything else touches linux-1
//! (main's ruling, 2026-11-28: "a full zig build test on server1 during a
//! lane's A/B or timing window would perturb it"). The runner's job hook
//! takes it for every job (`crane_release ci-hook`, installed by
//! install-runner); the job's FIRST step, `id: pool-slot`, runs `ci-hook
//! started` too - which finds the hook's slot and takes none, or takes the
//! one the hook did not - and an `if: always()` step runs `ci-hook
//! completed`. A claim of the job's own beside the hook's would nest a
//! second slot and can deadlock against a window's drain (main's ruling,
//! 12:43 PM ET 2026-11-28), so a definition claiming any other way breaks
//! the rule, and install-runner cancels its queued runs (unsafeOnRunner).
//!
//! The workflow files are YAML, read here only as far as the rules need:
//! the top-level `on:` key's triggers (a scalar, a flow list `[a, b]`, or a
//! block of `trigger:` keys / `- trigger` items), whether any line names
//! the runner (`self-hosted`, or the runner's own label), and per job its
//! steps' `id:` and `if:` keys. std only.

const std = @import("std");
const Allocator = std.mem.Allocator;

/// The label the self-hosted runner registers with, beside GitHub's
/// `self-hosted`: it runs on linux-2 (crane-server1 until the pool's host
/// rename, the user, 2026-12-15; [ruling rename1-1]).
pub const runner_label = "crane-linux-2";

/// The name the runner registers as (`crane_release install-runner`): its
/// host's. GitHub has no call that renames a registered runner, so a runner
/// registered before the rename keeps its old name until it registers again.
pub const runner_name = "linux-2";

/// The triggers a self-hosted workflow may have.
pub const allowed_triggers = [_][]const u8{ "push", "workflow_dispatch" };

/// The id of the job's first step, the one that holds the pool build slot.
pub const pool_slot_step = "pool-slot";
/// What the claim step and the release step run.
pub const hook_started = "ci-hook started";
pub const hook_completed = "ci-hook completed";

pub const Job = struct {
    name: []const u8,
    /// A line of the job names the self-hosted runner.
    self_hosted: bool = false,
    /// The `id:` of the job's first step.
    first_step_id: ?[]const u8 = null,
    /// The first step runs `ci-hook started`.
    first_step_claims: bool = false,
    /// A step runs `if: always()` and `ci-hook completed`.
    releases_slot: bool = false,
};

pub const Workflow = struct {
    /// The top-level `on:` triggers, in the file's order.
    triggers: []const []const u8,
    /// Some line names the self-hosted runner.
    self_hosted: bool,
    /// `push:` names a branch filter that is exactly `main`.
    push_main_only: bool,
    /// The top-level `jobs:`, in the file's order.
    jobs: []const Job = &.{},
};

fn namesRunner(line: []const u8) bool {
    return std.mem.indexOf(u8, line, "self-hosted") != null or std.mem.indexOf(u8, line, runner_label) != null;
}

/// `key: value` at the start of `body`: the key and the trimmed value.
fn keyValue(body: []const u8) ?struct { key: []const u8, value: []const u8 } {
    const colon = std.mem.indexOfScalar(u8, body, ':') orelse return null;
    return .{ .key = unquote(body[0..colon]), .value = unquote(body[colon + 1 ..]) };
}

/// One step being read: what the rules need of it.
const Step = struct {
    index: usize,
    id: ?[]const u8 = null,
    if_always: bool = false,
    runs_started: bool = false,
    runs_completed: bool = false,
};

fn endStep(job: *Job, step: ?Step) void {
    const st = step orelse return;
    if (st.index == 0) {
        job.first_step_id = st.id;
        job.first_step_claims = st.runs_started;
    }
    if (st.if_always and st.runs_completed) job.releases_slot = true;
}

fn indentOf(line: []const u8) usize {
    var n: usize = 0;
    while (n < line.len and line[n] == ' ') n += 1;
    return n;
}

fn stripComment(line: []const u8) []const u8 {
    // A `#` that starts a comment: at the line's start or after a space.
    var i: usize = 0;
    while (i < line.len) : (i += 1) {
        if (line[i] == '#' and (i == 0 or line[i - 1] == ' ')) return std.mem.trimEnd(u8, line[0..i], " ");
    }
    return std.mem.trimEnd(u8, line, " \r");
}

fn unquote(text: []const u8) []const u8 {
    const t = std.mem.trim(u8, text, " ");
    if (t.len >= 2 and (t[0] == '"' or t[0] == '\'') and t[t.len - 1] == t[0]) return t[1 .. t.len - 1];
    return t;
}

/// Read what the rule needs of one workflow file's text.
pub fn read(arena: Allocator, text: []const u8) !Workflow {
    var triggers: std.ArrayList([]const u8) = .empty;
    var self_hosted = false;
    var push_main_only = false;
    var lines = std.mem.splitScalar(u8, text, '\n');
    // Inside the top-level `on:` block: the indent of its children.
    var in_on = false;
    var on_child_indent: ?usize = null;
    var in_push = false;
    var push_indent: usize = 0;
    var in_branches = false;
    var branches: std.ArrayList([]const u8) = .empty;
    // Inside the top-level `jobs:` block: the jobs' indent, the current
    // job's keys' indent, its `steps:` items' indent and the step being read.
    var jobs: std.ArrayList(Job) = .empty;
    var in_jobs = false;
    var job_indent: ?usize = null;
    var job_key_indent: ?usize = null;
    var in_steps = false;
    var step_indent: ?usize = null;
    var step: ?Step = null;
    var steps_seen: usize = 0;
    while (lines.next()) |raw| {
        const line = stripComment(raw);
        if (namesRunner(line)) self_hosted = true;
        if (std.mem.trim(u8, line, " ").len == 0) continue;
        const indent = indentOf(line);
        const body = line[indent..];
        if (in_jobs and indent > 0) {
            if (job_indent == null) job_indent = indent;
            if (indent == job_indent.?) {
                if (jobs.items.len > 0) endStep(&jobs.items[jobs.items.len - 1], step);
                step = null;
                const kv = keyValue(body) orelse continue;
                try jobs.append(arena, .{ .name = kv.key });
                job_key_indent = null;
                in_steps = false;
                step_indent = null;
                steps_seen = 0;
                continue;
            }
            if (indent < job_indent.? or jobs.items.len == 0) continue;
            const job = &jobs.items[jobs.items.len - 1];
            if (namesRunner(line)) job.self_hosted = true;
            if (job_key_indent == null) job_key_indent = indent;
            if (indent == job_key_indent.?) {
                endStep(job, step);
                step = null;
                in_steps = std.mem.startsWith(u8, body, "steps:");
                step_indent = null;
                continue;
            }
            if (!in_steps) continue;
            if (step_indent == null and std.mem.startsWith(u8, body, "- ")) step_indent = indent;
            const item_indent = step_indent orelse continue;
            // A step's keys: on its `- ` line, or two deeper. Anything deeper
            // is a key's value (a `run: |` script), not the step's own key.
            var key_body: ?[]const u8 = null;
            if (indent == item_indent and std.mem.startsWith(u8, body, "- ")) {
                endStep(job, step);
                step = .{ .index = steps_seen };
                steps_seen += 1;
                key_body = body[2..];
            } else if (indent == item_indent + 2) key_body = body;
            if (step) |*st| {
                if (std.mem.indexOf(u8, body, hook_started) != null) st.runs_started = true;
                if (std.mem.indexOf(u8, body, hook_completed) != null) st.runs_completed = true;
                if (key_body) |kb| if (keyValue(kb)) |kv| {
                    if (std.mem.eql(u8, kv.key, "id")) st.id = kv.value;
                    if (std.mem.eql(u8, kv.key, "if") and std.mem.indexOf(u8, kv.value, "always()") != null) st.if_always = true;
                };
            }
            continue;
        }
        if (indent == 0) {
            if (in_jobs and jobs.items.len > 0) endStep(&jobs.items[jobs.items.len - 1], step);
            step = null;
            in_jobs = std.mem.startsWith(u8, body, "jobs:");
            job_indent = null;
            if (in_jobs) continue;
            in_on = false;
            in_push = false;
            in_branches = false;
            // `on:`, or `"on":` / `'on':` (YAML 1.1 reads a bare `on` as true).
            const key_end = std.mem.indexOfScalar(u8, body, ':') orelse continue;
            const key = unquote(body[0..key_end]);
            if (!std.mem.eql(u8, key, "on")) continue;
            const rest = std.mem.trim(u8, body[key_end + 1 ..], " ");
            if (rest.len == 0) {
                in_on = true;
                on_child_indent = null;
            } else if (rest[0] == '[') {
                const inner = std.mem.trim(u8, rest, "[] ");
                var items = std.mem.splitScalar(u8, inner, ',');
                while (items.next()) |item| try triggers.append(arena, unquote(item));
            } else try triggers.append(arena, unquote(rest));
            continue;
        }
        if (!in_on) continue;
        if (on_child_indent == null) on_child_indent = indent;
        if (indent == on_child_indent.?) {
            in_push = false;
            in_branches = false;
            var name = body;
            if (std.mem.startsWith(u8, name, "- ")) name = name[2..];
            if (std.mem.indexOfScalar(u8, name, ':')) |colon| name = name[0..colon];
            const trigger = unquote(name);
            try triggers.append(arena, trigger);
            if (std.mem.eql(u8, trigger, "push")) {
                in_push = true;
                push_indent = indent;
            }
            continue;
        }
        if (in_push and indent > push_indent) {
            if (std.mem.startsWith(u8, body, "branches:")) {
                in_branches = true;
                const rest = std.mem.trim(u8, body["branches:".len..], " ");
                if (rest.len > 0) {
                    var items = std.mem.splitScalar(u8, std.mem.trim(u8, rest, "[] "), ',');
                    while (items.next()) |item| try branches.append(arena, unquote(item));
                    in_branches = false;
                }
            } else if (in_branches and std.mem.startsWith(u8, body, "- ")) {
                try branches.append(arena, unquote(body[2..]));
            } else in_branches = false;
        }
    }
    if (in_jobs and jobs.items.len > 0) endStep(&jobs.items[jobs.items.len - 1], step);
    push_main_only = branches.items.len == 1 and std.mem.eql(u8, branches.items[0], "main");
    return .{ .triggers = try triggers.toOwnedSlice(arena), .self_hosted = self_hosted, .push_main_only = push_main_only, .jobs = try jobs.toOwnedSlice(arena) };
}

/// Each problem with `w` (named `name`), written to `out`; their number.
pub fn check(w: Workflow, name: []const u8, out: *std.Io.Writer) std.Io.Writer.Error!usize {
    if (!w.self_hosted) return 0;
    var problems: usize = 0;
    for (w.triggers) |trigger| {
        const allowed = for (allowed_triggers) |a| {
            if (std.mem.eql(u8, a, trigger)) break true;
        } else false;
        if (allowed) continue;
        try out.print("lint-workflows: {s}: runs on the self-hosted runner and triggers on `{s}`: only push (to main) and workflow_dispatch may start a self-hosted job - a pull request's code is a fork's\n", .{ name, trigger });
        problems += 1;
    }
    for (w.triggers) |trigger| if (std.mem.eql(u8, trigger, "push") and !w.push_main_only) {
        try out.print("lint-workflows: {s}: runs on the self-hosted runner and triggers on push without `branches: [main]`\n", .{name});
        problems += 1;
    };
    return problems;
}

fn claimsFirst(job: Job) bool {
    const id = job.first_step_id orelse return false;
    return std.mem.eql(u8, id, pool_slot_step) and job.first_step_claims;
}

/// Each job on the self-hosted runner that does not take a pool build slot
/// first, or never gives it back, written to `out`; their number.
pub fn checkPoolSlot(w: Workflow, name: []const u8, out: *std.Io.Writer) std.Io.Writer.Error!usize {
    var problems: usize = 0;
    for (w.jobs) |job| {
        if (!job.self_hosted) continue;
        if (!claimsFirst(job)) {
            try out.print("lint-workflows: {s}: job `{s}` runs on the self-hosted runner and its first step is not `id: {s}` running `{s}`: the job holds a pool build slot through the runner's job hook before anything else touches linux-1 (a claim of its own beside the hook's nests a second slot)\n", .{ name, job.name, pool_slot_step, hook_started });
            problems += 1;
        }
        if (!job.releases_slot) {
            try out.print("lint-workflows: {s}: job `{s}` runs on the self-hosted runner and no `if: always()` step runs `{s}` to give its build slot back\n", .{ name, job.name, hook_completed });
            problems += 1;
        }
    }
    return problems;
}

/// Whether the self-hosted runner must not run this definition: one of its
/// jobs runs there without taking a pool build slot first, or without
/// giving it back. GitHub runs a workflow as its triggering commit defines
/// it, so a run queued before a definition took the slot still runs without
/// one (run 46161194646, queued at a17f3145e, lane rel2, 2026-11-28);
/// install-runner cancels such runs before the runner comes online.
pub fn unsafeOnRunner(w: Workflow) bool {
    for (w.jobs) |job| {
        if (!job.self_hosted) continue;
        if (!claimsFirst(job) or !job.releases_slot) return true;
    }
    return false;
}

/// One workflow run, as GitHub's "list workflow runs for a repository"
/// gives it (GET /repos/{owner}/{repo}/actions/runs).
pub const Run = struct {
    id: u64,
    status: []const u8,
    head_sha: []const u8,
    /// The workflow file, e.g. `.github/workflows/test.yml`.
    path: []const u8,
    name: []const u8 = "",
};

/// The runs in a list-runs response, in its order.
pub fn parseRuns(arena: Allocator, json: []const u8) ![]const Run {
    const Raw = struct {
        workflow_runs: []const struct {
            id: u64,
            status: ?[]const u8 = null,
            head_sha: []const u8,
            path: []const u8,
            name: ?[]const u8 = null,
        },
    };
    const raw = try std.json.parseFromSliceLeaky(Raw, arena, json, .{ .ignore_unknown_fields = true });
    var runs: std.ArrayList(Run) = .empty;
    for (raw.workflow_runs) |r| try runs.append(arena, .{
        .id = r.id,
        .status = r.status orelse "",
        .head_sha = r.head_sha,
        .path = r.path,
        .name = r.name orelse "",
    });
    return runs.toOwnedSlice(arena);
}

pub fn main(init: std.process.Init) !u8 {
    const arena = init.arena.allocator();
    const io = init.io;
    var out_buffer: [4096]u8 = undefined;
    var out_file = std.Io.File.stdout().writerStreaming(io, &out_buffer);
    const out = &out_file.interface;
    defer out.flush() catch {};
    const dir_path = ".github/workflows";
    var dir = std.Io.Dir.cwd().openDir(io, dir_path, .{ .iterate = true }) catch |err| {
        try out.print("lint-workflows: {s}: {t}\n", .{ dir_path, err });
        return 1;
    };
    defer dir.close(io);
    var it = dir.iterate();
    var files: usize = 0;
    var self_hosted: usize = 0;
    var problems: usize = 0;
    while (try it.next(io)) |entry| {
        if (entry.kind != .file) continue;
        if (!std.mem.endsWith(u8, entry.name, ".yml") and !std.mem.endsWith(u8, entry.name, ".yaml")) continue;
        const text = try dir.readFileAlloc(io, entry.name, arena, .limited(1 << 20));
        const w = try read(arena, text);
        files += 1;
        if (w.self_hosted) self_hosted += 1;
        const path = try std.fmt.allocPrint(arena, "{s}/{s}", .{ dir_path, entry.name });
        problems += try check(w, path, out);
        problems += try checkPoolSlot(w, path, out);
    }
    if (problems != 0) {
        try out.print("lint-workflows: FAIL ({d} problem{s})\n", .{ problems, if (problems == 1) "" else "s" });
        return 1;
    }
    try out.print("lint-workflows: {d} workflows, {d} on the self-hosted runner, each started only by a push to main or by hand, each job there taking a pool build slot first.\n", .{ files, self_hosted });
    return 0;
}
