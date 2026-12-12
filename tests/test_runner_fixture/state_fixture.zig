//! A test executable whose tests each leave one kind of process state behind,
//! built with the Crane test runner (tests/test_runner/) in its failing mode
//! and run - one process per test - by tools/test_launcher/child.zig's tests:
//! the runner's state check must fail each by the name of the field it left
//! changed, and pass the tests that leave nothing or only start the process.
//! Not part of any suite: build.zig compiles it only for the launcher's tests.

const std = @import("std");
const runtime = @import("runtime");
const dom = @import("dom");

test "leaves nothing" {
    var scope = runtime.BrowserScope.init(std.testing.allocator);
    scope.deinit();
}

test "leaves a Browser alive" {
    // From the page allocator, so that only the state check sees it.
    const scope = try std.heap.page_allocator.create(runtime.BrowserScope);
    scope.* = runtime.BrowserScope.init(std.heap.page_allocator);
}

test "makes a standalone runtime of its own and ends it" {
    // What a test in a suite whose start makes none does (tests/html):
    // runtime.initializeRuntime, then deinitializeRuntime before it returns.
    runtime.initializeRuntime(std.testing.allocator);
    runtime.deinitializeRuntime();
}

test "makes a standalone runtime and leaves it" {
    // A test start of its own - `if none runs, initializeRuntime` - in a suite
    // whose process start makes none: every later test that makes and ends
    // its own replaces this one and ends with no standalone runtime at all
    // (lane testfix3: 8 tests-html tests ORDER-DEPENDENT after two such).
    // From the page allocator, so that only the state check sees it.
    if (runtime.BrowserScope.standalone() == null) runtime.initializeRuntime(std.heap.page_allocator);
}

fn noEntry(_: *runtime.Instance, _: *const anyopaque) anyerror!*runtime.Instance {
    return error.NotSupported;
}

fn noEntryId(_: *runtime.Instance) u64 {
    return 0;
}

const fake_entries: dom.navigation_history_entries.Implementation = .{ .create = noEntry, .entry_id = noEntryId };

test "installs a hook for itself, as startHooksForTest does" {
    // A unit test with no Browser starts the hooks it needs itself: the
    // process start's to make, so not a change it left.
    dom.process_start.installForTest(struct {
        fn installFake() void {
            dom.navigation_history_entries.install(fake_entries);
        }
    }.installFake);
}

test "starts the process, installing a hook" {
    // What a test may do: start the process (tests/v8/test_process.zig's
    // `start`), its hooks with it.
    try std.testing.expect(dom.process_start.begin());
    dom.navigation_history_entries.install(fake_entries);
    dom.process_start.finish(false);
}

test "overrides a hook and gives it back" {
    const override = dom.global_settings.overrideForTest();
    override.restore();
}

test "leaves a hook overridden" {
    // A swap the test never gives back: dom.Hook's override without its
    // restore().
    _ = dom.global_settings.overrideForTest();
}

test "leaves the process starting" {
    try std.testing.expect(dom.process_start.begin());
}

test "ends the process" {
    try std.testing.expect(dom.process_start.begin());
    dom.process_start.finish(false);
    dom.process_start.end();
}

test "leaves the active cleanup coordinator set" {
    const Left = struct {
        var coordinator: runtime.CleanupCoordinator = undefined;
    };
    Left.coordinator = runtime.CleanupCoordinator.init(std.heap.page_allocator);
    runtime.cleanup_coordinator.setActiveCoordinator(&Left.coordinator);
}

/// The leftover of "leaves a platform object in a standalone scope": its
/// type is the name the scope's end must print.
const LeftInAStandaloneScope = struct { value: u64 = 0 };
const left_methods = .{};
const left_vtable = runtime.VTable{
    .name = "LeftInAStandaloneScope",
    .deinit = null,
    .methods_ptr = &left_methods,
    .state_size = @sizeOf(LeftInAStandaloneScope),
    .state_align = @alignOf(LeftInAStandaloneScope),
};

// GH #409: a scope that is no Browser's ends holding a platform object - a
// slot and its State block - which fails the test, as a Browser's end does,
// and names what it held: the leftover's interface and its block's type.
test "leaves a platform object in a standalone scope" {
    var scope = runtime.BrowserScope.init(std.testing.allocator);
    defer scope.deinit();
    _ = try scope.slab.allocWithState(&left_vtable, LeftInAStandaloneScope);
}

// Not a state check: the runner's report of a failure. The error began on a
// thread the test made and crossed back as a value, as a test that runs a
// Browser on a thread of its own returns its body's error, so the test's
// own error return trace starts at that return and names no error; the
// runner must print the error's name itself (lane flakes9, queue 188).
test "fails with an error its own thread returned" {
    const Run = struct {
        failure: ?anyerror = null,
        fn thread(self: *@This()) void {
            self.failure = error.ReturnedByItsOwnThread;
        }
    };
    var run: Run = .{};
    const thread = try std.Thread.spawn(.{}, Run.thread, .{&run});
    thread.join();
    if (run.failure) |err| return err;
}
