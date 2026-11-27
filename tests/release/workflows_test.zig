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
        \\    runs-on: [self-hosted, Linux, X64, crane-server1]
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
        \\    runs-on: crane-server1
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
        \\    runs-on: [self-hosted, crane-server1]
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
        \\    runs-on: crane-server1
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
        \\    runs-on: [self-hosted, crane-server1]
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
        \\    runs-on: [self-hosted, crane-server1] # server1
    ));
}
