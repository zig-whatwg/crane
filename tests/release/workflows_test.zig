//! tools/release/workflows.zig: a workflow on the self-hosted runner starts
//! only from a push to main or by hand - never from a pull request.

const std = @import("std");
const testing = std.testing;
const workflows = @import("release_workflows");

fn problemsOf(text: []const u8) !usize {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const w = try workflows.read(arena.allocator(), text);
    var out: std.Io.Writer.Allocating = .init(testing.allocator);
    defer out.deinit();
    return workflows.check(w, "t.yml", &out.writer);
}

test "a self-hosted workflow on push to main and by hand passes" {
    try testing.expectEqual(@as(usize, 0), try problemsOf(
        \\name: Test Suite
        \\on:
        \\  push:
        \\    branches: [main]
        \\  workflow_dispatch:
        \\permissions:
        \\  contents: read
        \\jobs:
        \\  test:
        \\    runs-on: [self-hosted, Linux, X64, crane-linux-2]
        \\    steps:
        \\      - run: zig version
    ));
    try testing.expectEqual(@as(usize, 0), try problemsOf(
        \\on:
        \\  push:
        \\    branches:
        \\      - main
        \\jobs:
        \\  t:
        \\    runs-on: crane-linux-2
    ));
}

test "pull_request and pull_request_target on a self-hosted workflow fail, in every YAML form" {
    try testing.expectEqual(@as(usize, 1), try problemsOf(
        \\on:
        \\  push:
        \\    branches: [main]
        \\  pull_request:
        \\jobs:
        \\  t:
        \\    runs-on: [self-hosted, crane-linux-2]
    ));
    try testing.expectEqual(@as(usize, 1), try problemsOf(
        \\"on": [workflow_dispatch, pull_request_target]
        \\jobs:
        \\  t:
        \\    runs-on: self-hosted
    ));
    try testing.expectEqual(@as(usize, 1), try problemsOf(
        \\on: pull_request
        \\jobs:
        \\  t:
        \\    runs-on: crane-linux-2
    ));
    try testing.expectEqual(@as(usize, 1), try problemsOf(
        \\on:
        \\  - workflow_dispatch
        \\  - pull_request
        \\jobs:
        \\  t:
        \\    runs-on: [self-hosted]
    ));
}

test "a self-hosted workflow on push to any branch fails; a hosted one is not this rule's" {
    try testing.expectEqual(@as(usize, 1), try problemsOf(
        \\on:
        \\  push:
        \\jobs:
        \\  t:
        \\    runs-on: [self-hosted, crane-linux-2]
    ));
    try testing.expectEqual(@as(usize, 1), try problemsOf(
        \\on:
        \\  push:
        \\    branches: [main, 'lane/*']
        \\jobs:
        \\  t:
        \\    runs-on: [self-hosted]
    ));
    try testing.expectEqual(@as(usize, 0), try problemsOf(
        \\on:
        \\  pull_request:
        \\jobs:
        \\  t:
        \\    runs-on: ubuntu-24.04
    ));
}

test "comments do not count: a commented-out trigger or label is not one" {
    try testing.expectEqual(@as(usize, 0), try problemsOf(
        \\on:
        \\  workflow_dispatch:
        \\  # pull_request: never on the self-hosted runner
        \\jobs:
        \\  t:
        \\    runs-on: [self-hosted, crane-linux-2] # linux-2
    ));
}

// A job on the self-hosted runner runs on server1 beside the pool's builds
// and timed windows (A/Bs, cost pairs), so it holds a pool build slot first,
// as a crane-remote job does, and gives it back however the job ends (main's
// ruling, 2026-11-28: "a full zig build test on server1 during a lane's A/B or
// timing window would perturb it"). The runner's job hook takes it; the job's
// own claim and release go through the same `crane_release ci-hook`, so they
// find the hook's slot and never nest a second one (main, 12:43 PM ET).

fn slotProblemsOf(text: []const u8) !usize {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const w = try workflows.read(arena.allocator(), text);
    var out: std.Io.Writer.Allocating = .init(testing.allocator);
    defer out.deinit();
    return workflows.checkPoolSlot(w, "t.yml", &out.writer);
}

test "a self-hosted job takes a pool build slot first and gives it back in an always() step" {
    try testing.expectEqual(@as(usize, 0), try slotProblemsOf(
        \\on:
        \\  workflow_dispatch:
        \\jobs:
        \\  test:
        \\    runs-on: [self-hosted, crane-linux-2]
        \\    steps:
        \\      - name: Take a linux-2 build slot
        \\        id: pool-slot
        \\        run: |
        \\          "$HOME/actions-runner/hooks/crane_release" ci-hook started
        \\      - uses: actions/checkout@v4
        \\      - run: zig build test
        \\      - name: Give the build slot back
        \\        if: always()
        \\        run: ~/actions-runner/hooks/crane_release ci-hook completed
    ));
    try testing.expectEqual(@as(usize, 0), try slotProblemsOf(
        \\on: workflow_dispatch
        \\jobs:
        \\  t:
        \\    runs-on: crane-linux-2
        \\    steps:
        \\      - id: pool-slot
        \\        run: ~/actions-runner/hooks/crane_release ci-hook started
        \\      - if: ${{ always() }}
        \\        run: ~/actions-runner/hooks/crane_release ci-hook completed
    ));
}

test "a self-hosted job whose first step is not the slot claim fails" {
    // Checkout first: the WPT submodule's fetch is disk and network I/O on
    // server1 before the job has a slot.
    try testing.expectEqual(@as(usize, 1), try slotProblemsOf(
        \\on: workflow_dispatch
        \\jobs:
        \\  t:
        \\    runs-on: [self-hosted, crane-linux-2]
        \\    steps:
        \\      - uses: actions/checkout@v4
        \\      - id: pool-slot
        \\        run: ~/actions-runner/hooks/crane_release ci-hook started
        \\      - if: always()
        \\        run: ~/actions-runner/hooks/crane_release ci-hook completed
    ));
    // No claim and no release: both are named.
    try testing.expectEqual(@as(usize, 2), try slotProblemsOf(
        \\on: workflow_dispatch
        \\jobs:
        \\  t:
        \\    runs-on: [self-hosted]
        \\    steps:
        \\      - run: zig build test
    ));
}

test "a slot taken with no always() step to give it back fails" {
    try testing.expectEqual(@as(usize, 1), try slotProblemsOf(
        \\on: workflow_dispatch
        \\jobs:
        \\  t:
        \\    runs-on: [self-hosted, crane-linux-2]
        \\    steps:
        \\      - id: pool-slot
        \\        run: ~/actions-runner/hooks/crane_release ci-hook started
        \\      - run: zig build test
        \\      - run: ~/actions-runner/hooks/crane_release ci-hook completed
    ));
}

test "a GitHub-hosted job needs no slot; a self-hosted job beside it in the same file does" {
    try testing.expectEqual(@as(usize, 0), try slotProblemsOf(
        \\on: workflow_dispatch
        \\jobs:
        \\  hosted:
        \\    runs-on: ubuntu-24.04
        \\    steps:
        \\      - run: zig build test
        \\  server1:
        \\    runs-on: [self-hosted, crane-linux-2]
        \\    steps:
        \\      - id: pool-slot
        \\        run: ~/actions-runner/hooks/crane_release ci-hook started
        \\      - if: always()
        \\        run: ~/actions-runner/hooks/crane_release ci-hook completed
    ));
    try testing.expectEqual(@as(usize, 2), try slotProblemsOf(
        \\on: workflow_dispatch
        \\jobs:
        \\  hosted:
        \\    runs-on: ubuntu-24.04
        \\    steps:
        \\      - id: pool-slot
        \\        run: ~/actions-runner/hooks/crane_release ci-hook started
        \\  server1:
        \\    runs-on: [self-hosted, crane-linux-2]
        \\    steps:
        \\      - run: zig build test
    ));
}

test "a claim of the job's own beside the hook's fails: 997998159's inline claim nests a second slot" {
    // The job's first step is `id: pool-slot`, but it claims a slot by hand
    // and its release reads its own lease: beside the runner's hook that is
    // a second slot, and a window between the two deadlocks.
    try testing.expectEqual(@as(usize, 2), try slotProblemsOf(
        \\on:
        \\  push:
        \\    branches: [main]
        \\jobs:
        \\  test:
        \\    runs-on: [self-hosted, Linux, X64, crane-linux-2]
        \\    steps:
        \\      - name: Take a linux-2 build slot (waits out timed windows)
        \\        id: pool-slot
        \\        shell: bash
        \\        run: |
        \\          name="ci-${GITHUB_RUN_ID}"
        \\          until mkdir ~/crane-slots/1 2>/dev/null; do sleep 10; done
        \\          echo "lease=$lease" >> "$GITHUB_OUTPUT"
        \\      - uses: actions/checkout@v4
        \\      - name: Give the linux-2 build slot back
        \\        if: always()
        \\        env:
        \\          LEASE: ${{ steps.pool-slot.outputs.lease }}
        \\        run: kill "$LEASE"
    ));
}

test "text inside a run script is not the step's id or condition" {
    try testing.expectEqual(@as(usize, 2), try slotProblemsOf(
        \\on: workflow_dispatch
        \\jobs:
        \\  t:
        \\    runs-on: [self-hosted, crane-linux-2]
        \\    steps:
        \\      - run: |
        \\          echo "id: pool-slot"
        \\          - id: pool-slot
        \\          echo "if: always()"
    ));
}

// GitHub runs a workflow as its triggering commit defines it: a run queued
// before the slot claim landed would run on the self-hosted runner without
// one (run 46161194646, lane rel2, 2026-11-28). install-runner cancels each
// queued run whose definition at its own commit is unsafe on the runner.

fn unsafe(text: []const u8) !bool {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    return workflows.unsafeOnRunner(try workflows.read(arena.allocator(), text));
}

test "a definition with a self-hosted job that takes no slot is unsafe on the runner; one that takes it is not" {
    // test.yml as a17f3145e defined it: on the runner, no claim.
    try testing.expect(try unsafe(
        \\on:
        \\  push:
        \\    branches: [main]
        \\  workflow_dispatch:
        \\jobs:
        \\  test:
        \\    runs-on: [self-hosted, Linux, X64, crane-linux-2]
        \\    steps:
        \\      - uses: actions/checkout@v4
        \\      - run: zig build test -j2
    ));
    // ... and as it claims now: through the runner's job hook.
    try testing.expect(!try unsafe(
        \\on:
        \\  push:
        \\    branches: [main]
        \\jobs:
        \\  test:
        \\    runs-on: [self-hosted, Linux, X64, crane-linux-2]
        \\    steps:
        \\      - name: Take a linux-2 build slot
        \\        id: pool-slot
        \\        run: ~/actions-runner/hooks/crane_release ci-hook started
        \\      - uses: actions/checkout@v4
        \\      - if: always()
        \\        run: ~/actions-runner/hooks/crane_release ci-hook completed
    ));
    // A workflow on GitHub's runners never reaches this one.
    try testing.expect(!try unsafe(
        \\on: [push, pull_request]
        \\jobs:
        \\  wpt:
        \\    runs-on: ubuntu-24.04
        \\    steps:
        \\      - run: make
    ));
    // A claim with no release still holds the slot past the job: unsafe.
    try testing.expect(try unsafe(
        \\on: workflow_dispatch
        \\jobs:
        \\  hosted:
        \\    runs-on: macos-15
        \\  t:
        \\    runs-on: crane-linux-2
        \\    steps:
        \\      - id: pool-slot
        \\        run: ~/actions-runner/hooks/crane_release ci-hook started
    ));
}

test "the runs GitHub lists: each run's id, status, commit and workflow file" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const runs = try workflows.parseRuns(arena.allocator(),
        \\{"total_count":2,"workflow_runs":[
        \\ {"id":46161194646,"name":"Test Suite","status":"queued","conclusion":null,
        \\  "head_sha":"a17f3145e0c6f1f4f0d1b1b7c5f9c0de5c7a9b21","path":".github/workflows/test.yml",
        \\  "event":"push","run_attempt":1,"actor":{"login":"x"}},
        \\ {"id":46170211407,"name":"Test Suite","status":"pending","conclusion":null,
        \\  "head_sha":"9979981593e1c0a0b6d4f2a1c3e5d7f9a0b1c2d3","path":".github/workflows/test.yml",
        \\  "event":"push","run_attempt":1}
        \\]}
    );
    try testing.expectEqual(@as(usize, 2), runs.len);
    try testing.expectEqual(@as(u64, 46161194646), runs[0].id);
    try testing.expectEqualStrings("queued", runs[0].status);
    try testing.expectEqualStrings("a17f3145e0c6f1f4f0d1b1b7c5f9c0de5c7a9b21", runs[0].head_sha);
    try testing.expectEqualStrings(".github/workflows/test.yml", runs[0].path);
    try testing.expectEqualStrings("Test Suite", runs[1].name);
    try testing.expectEqualStrings("pending", runs[1].status);
    try testing.expectEqual(@as(usize, 0), (try workflows.parseRuns(arena.allocator(), "{\"total_count\":0,\"workflow_runs\":[]}")).len);
}

test "with the job hook installed, a definition that claims its own slot is unsafe on the runner too (run 46170211407, at 997998159)" {
    try testing.expect(try unsafe(
        \\on:
        \\  push:
        \\    branches: [main]
        \\jobs:
        \\  test:
        \\    runs-on: [self-hosted, Linux, X64, crane-linux-2]
        \\    steps:
        \\      - id: pool-slot
        \\        run: |
        \\          until mkdir ~/crane-slots/1 2>/dev/null; do sleep 10; done
        \\      - if: always()
        \\        env:
        \\          LEASE: ${{ steps.pool-slot.outputs.lease }}
        \\        run: kill "$LEASE"
    ));
}

test "the self-hosted runner is linux-2's: it registers as linux-2 with the label crane-linux-2 (the pool's host rename, the user, 2026-12-15; [ruling rename1-1])" {
    try testing.expectEqualStrings("crane-linux-2", workflows.runner_label);
    try testing.expectEqualStrings("linux-2", workflows.runner_name);
}
