//! The Crane test runner sets the process's SIGPIPE and SIGIO dispositions
//! once, at its start, and no test changes them (GH #228).
//!
//! std's Io.Threaded installs its no-op handler for SIGPIPE and SIGIO when
//! it is made and puts back what it found when it is deinited. The runner
//! makes a fresh one for every test (std.testing.io_instance). With nothing
//! under it, each test's end put SIG_DFL back - the dispositions flipped at
//! every test's start and end, and between tests a SIGPIPE killed the
//! process. On macOS a disposition written while that signal is being
//! delivered to another thread is a crash there: sigaction writes the action
//! before it clears pending instances, without the lock delivery holds, and
//! delivery reads the action again (xnu bsd/kern/kern_sig.c setsigvec,
//! postsig_locked) - SIG_DFL then kills the process, SIG_IGN jumps to 0x1.
//! As start.zig does for every production root, the runner makes one
//! Io.Threaded for the process's life before anything else, so every test's
//! own Io finds std's handler and leaves it there.

const std = @import("std");
const testing = std.testing;
const posix = std.posix;

fn handlerOf(action: posix.Sigaction) usize {
    return if (action.handler.handler) |h| @intFromPtr(h) else 0;
}

fn disposition(sig: posix.SIG) usize {
    var action: posix.Sigaction = undefined;
    posix.sigaction(sig, null, &action);
    return handlerOf(action);
}

test "a test's Io leaves SIGPIPE and SIGIO as the process start set them: they never change between tests" {
    const io = &testing.io_instance;
    try testing.expect(io.have_signal_handler);
    // While the test runs: std's no-op handler, neither SIG_DFL nor SIG_IGN.
    const pipe_now = disposition(.PIPE);
    const io_now = disposition(.IO);
    try testing.expect(pipe_now > 1);
    try testing.expect(io_now > 1);
    // What this test's Io puts back when the test ends is what the process
    // had before the test: the same handler, so nothing is written that
    // changes either disposition.
    try testing.expectEqual(pipe_now, handlerOf(io.old_sig_pipe));
    try testing.expectEqual(io_now, handlerOf(io.old_sig_io));
}
