//! HTML 6.4.1 "Tracking user activation", the data model: each Window has a
//! last activation timestamp and a last history-action activation timestamp.
//!
//! They are the Window's own state, and no IDL member sets them - the
//! activation notification, activation consumption and history-action
//! consumption do (src/html/user_activation.zig). So Window installs this
//! hook from its installHooks, and the algorithms reach the timestamps through it,
//! without importing Window.
//!
//! A timestamp is milliseconds on the Window's Browser's monotonic clock
//! (platform.BrowserClock; HR-Time's "unsafe shared current time", before
//! coarsening), so one Window's timestamp compares with another's of its
//! Browser - the only Windows an activation reaches; positive infinity means
//! never activated and negative infinity means consumed, as in the spec.
//! That clock is the platform's own unless the Browser has one of its own
//! (the testing platform's virtual clock): Blink's activation is
//! base::TimeTicks::Now() + kActivationLifespan (5 s) when activated and
//! base::TimeTicks::Now() <= that expiry when asked
//! (third_party/blink/common/frame/user_activation_state.cc,
//! UserActivationState::ActivateTransientState and IsActiveInternal;
//! chromium/src main, read 2026-12-14), and the MOCK_TIME a Chromium test
//! runs on (base/test/task_environment.h) overrides that TimeTicks::Now().
//! A test on the virtual clock then holds an activation for exactly 5
//! virtual seconds, however long its host stalls (GH #462).
//!
//! Spec: https://html.spec.whatwg.org/multipage/interaction.html#user-activation-data-model
//!
//! lint-impls: hook for Window

const std = @import("std");
const process_start = @import("process_start.zig");
const Hook = @import("hook.zig").Hook;
const runtime = @import("runtime");
const clock = @import("clock");

/// Milliseconds of the process's shared monotonic clock (HR-Time "unsafe
/// shared current time"), with nanosecond resolution: the platform's clock,
/// which a Browser's own clock reads unless it has one of its own. For a
/// clock that belongs to no Window (a select's typeahead session); an
/// activation timestamp is on its Window's clock (`currentTime`).
pub fn sharedCurrentTime() f64 {
    return @as(f64, @floatFromInt(clock.monotonicNanos())) / std.time.ns_per_ms;
}

/// "The current high resolution time" given `window`, for its activation
/// timestamps: milliseconds of its Browser's monotonic clock, with
/// nanosecond resolution - the process's (`sharedCurrentTime`) when no
/// Window implementation is installed or `window` is not a Window.
pub fn currentTime(window: *runtime.Instance) f64 {
    const impl = implementation.get() orelse return sharedCurrentTime();
    return impl.now(window) orelse sharedCurrentTime();
}

/// A Window's two user activation timestamps. The defaults are the spec's
/// initial values: positive infinity, never activated.
pub const Timestamps = struct {
    last_activation: f64 = std.math.inf(f64),
    last_history_action_activation: f64 = std.math.inf(f64),
};

/// What Window supplies.
pub const Implementation = struct {
    /// `window`'s timestamps, or null when `window` is not a Window.
    get: *const fn (window: *runtime.Instance) ?Timestamps,
    /// Set `window`'s timestamps; nothing when it is not a Window.
    set: *const fn (window: *runtime.Instance, timestamps: Timestamps) void,
    /// Now on `window`'s Browser's monotonic clock, in milliseconds; null
    /// when `window` is not a Window.
    now: *const fn (window: *runtime.Instance) ?f64,
    /// How many trusted user-input dispatches `window` is inside
    /// (`handlingUserInput`), or null when it is not a Window.
    input_depth: ?*const fn (window: *runtime.Instance) ?u32 = null,
    /// Set that count; nothing when `window` is not a Window.
    set_input_depth: ?*const fn (window: *runtime.Instance, depth: u32) void = null,
};

/// Process-wide, written once at start-up (process_start.zig).
var implementation: Hook(?Implementation) = .init(null);

/// Called by Window's installHooks, once, at process start (process_start.zig).
pub fn install(impl: Implementation) void {
    implementation.install(impl);
}

/// `window`'s timestamps. Before any Window exists there is no Window to
/// have been activated: the initial values.
pub fn get(window: *runtime.Instance) Timestamps {
    const impl = implementation.get() orelse return .{};
    return impl.get(window) orelse .{};
}

/// Set `window`'s timestamps.
pub fn set(window: *runtime.Instance, timestamps: Timestamps) void {
    const impl = implementation.get() orelse return;
    impl.set(window, timestamps);
}

/// Whether `window` is handling user input (GitHub #560, [ruling net10-3]):
/// it is dispatching a trusted user-input event - its listeners, their
/// microtasks and its default action (src/html/user_activation.zig
/// `beginHandlingUserInput`). Not HTML's transient activation, which lasts
/// five seconds past the input: Gecko's UserActivation::IsHandlingUserInput
/// (dom/base/UserActivation.cpp, sUserInputEventDepth > 0), whose
/// requests take the urgent connection class. Not a Window, or none
/// installed: false.
pub fn handlingUserInput(window: *runtime.Instance) bool {
    const impl = implementation.get() orelse return false;
    const depth_of = impl.input_depth orelse return false;
    return (depth_of(window) orelse 0) != 0;
}

/// `window` begins handling a trusted user-input event.
pub fn raiseInputDepth(window: *runtime.Instance) void {
    const impl = implementation.get() orelse return;
    const depth_of = impl.input_depth orelse return;
    const set_depth = impl.set_input_depth orelse return;
    const depth = depth_of(window) orelse return;
    set_depth(window, depth +| 1);
}

/// `window` is done handling one (`raiseInputDepth`).
pub fn lowerInputDepth(window: *runtime.Instance) void {
    const impl = implementation.get() orelse return;
    const depth_of = impl.input_depth orelse return;
    const set_depth = impl.set_input_depth orelse return;
    const depth = depth_of(window) orelse return;
    set_depth(window, depth -| 1);
}

test "without an installed implementation every window reads as never activated" {
    const override = implementation.overrideForTest(null);
    defer override.restore();
    // Never dereferenced: with no implementation nothing reads the window.
    var window: runtime.Instance = undefined;
    const timestamps = get(&window);
    try std.testing.expect(std.math.isPositiveInf(timestamps.last_activation));
    try std.testing.expect(std.math.isPositiveInf(timestamps.last_history_action_activation));
    set(&window, .{ .last_activation = 1 });
    // And its time is the process's clock.
    const before = sharedCurrentTime();
    const now = currentTime(&window);
    try std.testing.expect(now >= before and now <= sharedCurrentTime());
}

test "get and set forward to the installed implementation" {
    const override = implementation.overrideForTest(implementation.get());
    defer override.restore();
    const Fake = struct {
        var stored: Timestamps = .{};
        fn get(_: *runtime.Instance) ?Timestamps {
            return stored;
        }
        fn set(_: *runtime.Instance, timestamps: Timestamps) void {
            stored = timestamps;
        }
        fn now(_: *runtime.Instance) ?f64 {
            return 42.5;
        }
    };
    install(.{ .get = &Fake.get, .set = &Fake.set, .now = &Fake.now });
    var window: runtime.Instance = undefined;
    set(&window, .{ .last_activation = 5, .last_history_action_activation = 3 });
    try std.testing.expectEqual(@as(f64, 5), get(&window).last_activation);
    try std.testing.expectEqual(@as(f64, 3), get(&window).last_history_action_activation);
    // A window's time is its implementation's clock, not the process's.
    try std.testing.expectEqual(@as(f64, 42.5), currentTime(&window));
}

test "the user-input depth: handling while raised, nested raises counted, never below zero, false with no implementation" {
    const override = implementation.overrideForTest(implementation.get());
    defer override.restore();
    const Fake = struct {
        var depth: u32 = 0;
        fn get(_: *runtime.Instance) ?Timestamps {
            return .{};
        }
        fn set(_: *runtime.Instance, _: Timestamps) void {}
        fn now(_: *runtime.Instance) ?f64 {
            return 0;
        }
        fn inputDepth(_: *runtime.Instance) ?u32 {
            return depth;
        }
        fn setInputDepth(_: *runtime.Instance, d: u32) void {
            depth = d;
        }
    };
    install(.{ .get = &Fake.get, .set = &Fake.set, .now = &Fake.now, .input_depth = &Fake.inputDepth, .set_input_depth = &Fake.setInputDepth });
    var window: runtime.Instance = undefined;
    try std.testing.expect(!handlingUserInput(&window));
    raiseInputDepth(&window);
    raiseInputDepth(&window);
    try std.testing.expect(handlingUserInput(&window));
    lowerInputDepth(&window);
    try std.testing.expect(handlingUserInput(&window));
    lowerInputDepth(&window);
    try std.testing.expect(!handlingUserInput(&window));
    lowerInputDepth(&window);
    try std.testing.expectEqual(@as(u32, 0), Fake.depth);
    const none = implementation.overrideForTest(null);
    defer none.restore();
    try std.testing.expect(!handlingUserInput(&window));
}
