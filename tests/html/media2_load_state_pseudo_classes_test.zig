//! LoadState is the one writer of what HTML 4.16.3's media pseudo-classes
//! read (paused, seeking, networkState, the ready state, is currently
//! stalled): every change of a match reaches its owner's
//! pseudo_classes_changed, and nothing else does (lane media2). The owner
//! (HTMLMediaElement) invalidates style there, as Blink's HTMLMediaElement
//! setters call PseudoStateChanged.
const std = @import("std");
const testing = std.testing;
const LoadState = @import("html_core").media.LoadState;

/// A LoadState with an observer that records each report, and checks that a
/// report always says something changed since the last one.
const Observed = struct {
    load: LoadState,
    reported: u8,
    reports: usize = 0,
    spurious: usize = 0,

    fn init(self: *Observed) void {
        self.* = .{ .load = LoadState.init(testing.allocator), .reported = 0 };
        self.reported = @bitCast(self.load.pseudoClasses());
        self.load.pseudo_classes_changed = changed;
    }

    fn changed(load: *LoadState) void {
        const self: *Observed = @alignCast(@fieldParentPtr("load", load));
        const now: u8 = @bitCast(load.pseudoClasses());
        if (now == self.reported) self.spurious += 1;
        self.reported = now;
        self.reports += 1;
    }

    /// Every match the state has now was reported.
    fn expectCurrent(self: *Observed) !void {
        try testing.expectEqual(@as(u8, @bitCast(self.load.pseudoClasses())), self.reported);
        try testing.expectEqual(@as(usize, 0), self.spurious);
    }
};

test "media2: the pseudo-classes follow HTML 4.16.3's definitions" {
    var state = LoadState.init(testing.allocator);
    defer state.deinit();
    const initial = state.pseudoClasses();
    try testing.expect(initial.paused and !initial.seeking and !initial.buffering and !initial.stalled);
    // :buffering: not paused, NETWORK_LOADING, HAVE_CURRENT_DATA or less.
    state.paused = false;
    state.network = .loading;
    for ([_]LoadState.Ready{ .nothing, .metadata, .current_data }) |ready| {
        state.ready = ready;
        try testing.expect(state.pseudoClasses().buffering);
    }
    for ([_]LoadState.Ready{ .future_data, .enough_data }) |ready| {
        state.ready = ready;
        try testing.expect(!state.pseudoClasses().buffering);
    }
    state.ready = .nothing;
    for ([_]LoadState.Network{ .empty, .idle, .no_source }) |network| {
        state.network = network;
        try testing.expect(!state.pseudoClasses().buffering);
    }
    state.network = .loading;
    state.paused = true;
    try testing.expect(!state.pseudoClasses().buffering);
    // :stalled: :buffering and is currently stalled.
    state.stalled = true;
    try testing.expect(!state.pseudoClasses().stalled);
    state.paused = false;
    try testing.expect(state.pseudoClasses().stalled);
    state.ready = .future_data;
    try testing.expect(!state.pseudoClasses().stalled);
}

test "media2: set reports a change of a match, and only that" {
    var observed: Observed = undefined;
    observed.init();
    defer observed.load.deinit();
    // Paused alone flips :playing/:paused.
    observed.load.set(.paused, false);
    try testing.expectEqual(@as(usize, 1), observed.reports);
    // Writing the same value reports nothing.
    observed.load.set(.paused, false);
    try testing.expectEqual(@as(usize, 1), observed.reports);
    // networkState moves no match until it is NETWORK_LOADING while playing.
    observed.load.set(.network, .no_source);
    try testing.expectEqual(@as(usize, 1), observed.reports);
    observed.load.set(.network, .loading);
    try testing.expectEqual(@as(usize, 2), observed.reports);
    try testing.expect(observed.load.pseudoClasses().buffering);
    // Is currently stalled matters only while buffering.
    observed.load.set(.stalled, true);
    try testing.expectEqual(@as(usize, 3), observed.reports);
    observed.load.set(.ready, .metadata);
    try testing.expectEqual(@as(usize, 3), observed.reports);
    observed.load.set(.ready, .enough_data);
    try testing.expectEqual(@as(usize, 4), observed.reports);
    observed.load.set(.stalled, false);
    try testing.expectEqual(@as(usize, 4), observed.reports);
    observed.load.set(.seeking, true);
    try testing.expectEqual(@as(usize, 5), observed.reports);
    try observed.expectCurrent();
}

/// Random LoadState steps, as an owner makes them: after each, every match
/// the state has was reported, and no report was spurious - so no step
/// writes a pseudo-class input past `set`.
fn randomSteps(seed: u64) !void {
    var observed: Observed = undefined;
    observed.init();
    defer observed.load.deinit();
    var prng = std.Random.DefaultPrng.init(seed);
    const random = prng.random();
    const s = &observed.load;
    for (0..2000) |_| {
        const generation = if (random.uintLessThan(u8, 8) == 0) s.generation -% 1 else s.generation;
        const loop = random.boolean();
        switch (random.uintLessThan(u8, 22)) {
            0 => _ = s.beginLoad(),
            1 => _ = s.beginSelection(),
            2 => _ = s.select(generation, .{ .provider_object = random.uintLessThan(u8, 4) == 0, .src_attribute = random.boolean(), .source_child = random.boolean() }, random.boolean()),
            3 => _ = s.deferLazy(generation),
            4 => _ = s.resumeLazy(),
            5 => _ = try s.candidate(generation, .{ .url = switch (random.uintLessThan(u8, 3)) {
                0 => null,
                1 => "",
                else => "https://example.test/a.wav",
            }, .media_matches = random.boolean(), .known_unsupported_type = random.uintLessThan(u8, 4) == 0 }),
            6 => _ = s.failCandidate(generation),
            7 => _ = s.nextCandidate(generation, random.boolean(), random.boolean()),
            8 => _ = s.runDedicatedFailure(generation),
            9 => s.endLoadDelay(generation),
            10 => s.cancel(),
            11 => s.fatalFailure(generation, if (random.boolean()) .network else .decode),
            12 => s.suspendFetch(generation),
            13 => _ = s.decoderData(generation, if (random.boolean()) .metadata else .current_data, random.boolean(), loop),
            14 => _ = s.changeReady(@fromBackingInt(random.uintLessThan(u16, 5)), loop),
            15 => _ = s.advance(@as(f64, @floatFromInt(random.uintLessThan(u8, 4))) / 2, loop),
            16 => _ = s.play(loop),
            17 => _ = s.autoplay(),
            18 => _ = s.pause(),
            19 => _ = s.beginSeek(@as(f64, @floatFromInt(random.uintLessThan(u8, 4)))),
            20 => _ = s.finishSeek(if (random.boolean()) s.seek_id else s.seek_id -% 1),
            else => {
                _ = s.setDuration(@as(f64, @floatFromInt(random.uintLessThan(u8, 3))));
                s.set(.stalled, random.boolean());
            },
        }
        try observed.expectCurrent();
    }
}

test "media2: no LoadState step changes a pseudo-class match without reporting it" {
    try randomSteps(1);
    try randomSteps(20261128);
    try randomSteps(0xdecafbad);
}
