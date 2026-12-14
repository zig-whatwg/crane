//! Why each full-document style update ran (GitHub #427, part of #119).
//!
//! HTML update the rendering 16.2.1's "recalculate styles" (engine.
//! recalculateStyles) resolves every element of a document only when a
//! style input of the whole document moved since the last update - the
//! AnimationGate.Inputs (the style tree version, the generation, the slot
//! version, the five singletons) or the sheets version, or the last update
//! met a volatile style - and otherwise walks only the subtrees a handled
//! change marked (invalidation.zig). On heavy pages those full walks ran
//! back to back (docs/lessons/debugging-a-full-walk-disappears-only-when-
//! every-trigger-in-its-window-is-gone.md), and which inputs moved was
//! known only from scratch builds (debugging-name-the-mark-that-forced-
//! each-full-walk-before-choosing-a-lever.md). So every build counts them:
//! each full update by caller (the rendering update's step 16, or a read a
//! script forced) and by every input that moved, the generation by the
//! site that moved it (`GenerationCause`, recorded as it moves); a marked
//! update by caller. Only non-clean updates count, a few increments each:
//! nothing per element and nothing on a clean read.
//!
//! Blink names the same thing: every SetNeedsStyleRecalc carries a
//! StyleChangeReasonForTracing (third_party/blink/renderer/core/css/
//! style_change_reason.h, BSD-3: kActiveStylesheetsUpdate, kPseudoClass,
//! kFonts, kSettings, kStyleInvalidator, ...), which its DevTools trace
//! reports with each style recalculation (the "StyleRecalcInvalidation-
//! Tracking" events of the devtools.timeline.invalidationTracking
//! category). Read for the design, nothing copied.
//!
//! Measurement (the same counts, per update, with times): a Browser whose
//! `UpdateTrace` supplement is on - the console sets it when
//! CRANE_STYLE_UPDATE_TRACE=1 (tools/repl.zig) - logs one
//! std.log.scoped(.style_updates) line per non-clean update and per
//! generation move. Off, it costs one branch where a line would be.

const std = @import("std");
const runtime = @import("runtime");

/// Who ran the update.
pub const Caller = enum(u1) {
    /// HTML update the rendering step 16 (dom.update_the_rendering
    /// styleAndLayout).
    rendering,
    /// A layout-dependent read a script made (engine.updateStyleForRead).
    forced_read,
};

/// What moved the generation every cached style is keyed on (each site of
/// StyleEngine.moveGeneration).
pub const GenerationCause = enum(u4) {
    /// The active sheets were rebuilt and the change was not scoped to
    /// some styles (StyleEngine.ensureActive).
    sheets_rebuilt,
    /// The environment variables (StyleEngine.environmentChanged,
    /// observeEnvironment).
    environment,
    /// The top layer's revision (observeTopLayer).
    top_layer,
    /// :focus-visible's inputs (observeFocusVisible).
    focus_visible,
    /// A dynamic pseudo-class state change the invalidation did not handle
    /// (notifyDynamicStateChanged: :defined, form control states, media).
    dynamic_state,
    /// An SVG animation's override style (animatedOverrideStyleChanged).
    svg_animation,
    /// A script property registration (registerProperty).
    registered_property,
    /// The page's supported color schemes (HTML 4.2.5.1's re-run).
    color_schemes,
    /// The dynamic view transition style sheet (setViewTransitionSheet).
    view_transition,
    /// A slot assignment change with no room for the slot version
    /// (moveSlotVersion's fallback).
    slot_fallback,
};

pub const generation_cause_count = @typeInfo(GenerationCause).@"enum".field_names.len;

/// The generation causes since the last full update, one bit each.
pub const GenerationCauses = std.EnumSet(GenerationCause);

/// Why a full update ran: every input that moved since the last one. One
/// update can have several.
pub const Cause = enum(u8) {
    /// No update had run (or the last one could not finish).
    first,
    /// The style tree version: a DOM change the invalidation did not
    /// handle (invalidation.zig "THE DEFAULT IS DOCUMENT-WIDE").
    tree,
    /// The slot version (StyleEngine.moveSlotVersion).
    slot,
    /// The singletons, in singletonKey's order.
    focus,
    hover,
    pointed,
    active,
    target,
    /// The sheets version: a sheet was made, removed or changed one of its
    /// flags (StyleEngine.sheetsChanged).
    sheets,
    /// The last update met a volatile style.
    volatile_style,
    /// The generation, by what moved it (`GenerationCause`, in its order).
    sheets_rebuilt,
    environment,
    top_layer,
    focus_visible,
    dynamic_state,
    svg_animation,
    registered_property,
    color_schemes,
    view_transition,
    slot_fallback,
    /// The generation moved with no cause recorded (a move before the
    /// document's rare state existed); a test pins it at 0 for every site.
    generation_other,

    /// The cause a generation move gives.
    pub fn ofGeneration(cause: GenerationCause) Cause {
        return @fromBackingInt(@intCast(@backingInt(Cause.sheets_rebuilt) + @as(u8, @backingInt(cause))));
    }

    /// The singleton at `index` of singletonKey.
    pub fn ofSingleton(index: usize) Cause {
        return @fromBackingInt(@intCast(@backingInt(Cause.focus) + @as(u8, @intCast(index))));
    }
};

pub const cause_count = @typeInfo(Cause).@"enum".field_names.len;

/// The causes of one full update.
pub const Causes = std.EnumSet(Cause);

/// A document's style updates (AnimationGate.counts).
pub const Counts = struct {
    /// Full-document updates, by caller.
    full: [2]u32 = @splat(0),
    /// Marked-subtree updates, by caller.
    marked: [2]u32 = @splat(0),
    /// Full updates by caller and cause: one update counts once under each
    /// of its causes.
    causes: [2][cause_count]u32 = @splat(@splat(0)),
    /// The time the full updates took, by caller (ns, the monotonic clock).
    full_ns: [2]u64 = @splat(0),

    /// One full update by `caller`, for `causes`, that took `ns`.
    pub fn recordFull(self: *Counts, caller: Caller, causes: Causes, ns: u64) void {
        const c = @backingInt(caller);
        self.full[c] +|= 1;
        self.full_ns[c] +|= ns;
        var it = causes.iterator();
        while (it.next()) |cause| self.causes[c][@backingInt(cause)] +|= 1;
    }

    /// One marked-subtree update by `caller`.
    pub fn recordMarked(self: *Counts, caller: Caller) void {
        self.marked[@backingInt(caller)] +|= 1;
    }

    /// The full updates by `caller` that `cause` was among.
    pub fn of(self: *const Counts, caller: Caller, cause: Cause) u32 {
        return self.causes[@backingInt(caller)][@backingInt(cause)];
    }
};

/// A Browser's switch for the per-update trace (a BrowserScope
/// supplement: `enable`). Read once per document, when its gate opens
/// (engine.noteAnimationDeclaration).
pub const UpdateTrace = struct {
    enabled: bool = false,

    pub fn init(allocator: std.mem.Allocator) UpdateTrace {
        _ = allocator;
        return .{};
    }

    pub fn deinit(self: *UpdateTrace) void {
        _ = self;
    }
};

/// Turn the trace on for the documents of `scope`'s Browser whose gate opens
/// from now on.
pub fn enable(scope: *runtime.BrowserScope) std.mem.Allocator.Error!void {
    (try scope.of(UpdateTrace)).enabled = true;
}

/// Whether `document`'s Browser traces its style updates.
pub fn traceEnabled(document: *runtime.Instance) bool {
    const scope = document.ctx.browser_scope orelse return false;
    const trace = scope.existing(UpdateTrace) orelse return false;
    return trace.enabled;
}

const log = std.log.scoped(.style_updates);

fn monotonicMs() f64 {
    return @as(f64, @floatFromInt(@import("platform").monotonicNow().ns)) / std.time.ns_per_ms;
}

/// The trace line of one non-clean update: the monotonic clock, the
/// document's own clock (performance.now()), who ran it, whether it walked
/// the whole document, its causes and how long it took.
pub fn traceUpdate(document: *runtime.Instance, caller: Caller, full: bool, causes: Causes, ns: u64) void {
    var buffer: [512]u8 = undefined;
    const names = causeNames(&buffer, causes);
    const now = monotonicMs();
    const relative = @import("../performance_timeline.zig").relativeCoarseTime(document.ctx, now) orelse -1;
    log.info("{d:.3} doc={x} rel={d:.3} update {t} {s} causes={s} us={d}", .{ now, @intFromPtr(document), relative, caller, if (full) "full" else "marked", names, ns / std.time.ns_per_us });
}

/// The trace line of one generation move.
pub fn traceGeneration(engine_address: usize, cause: GenerationCause) void {
    log.info("{d:.3} engine={x} generation {t}", .{ monotonicMs(), engine_address, cause });
}

/// `causes` as comma-separated names, in `buffer`.
pub fn causeNames(buffer: []u8, causes: Causes) []const u8 {
    var writer: std.Io.Writer = .fixed(buffer);
    var it = causes.iterator();
    var first = true;
    while (it.next()) |cause| {
        if (!first) writer.writeByte(',') catch break;
        writer.writeAll(@tagName(cause)) catch break;
        first = false;
    }
    if (first) writer.writeAll("none") catch {};
    return writer.buffered();
}

test "a generation cause maps to the cause of its name" {
    inline for (@typeInfo(GenerationCause).@"enum".field_names) |name| {
        const cause = Cause.ofGeneration(@field(GenerationCause, name));
        try std.testing.expectEqualStrings(name, @tagName(cause));
    }
    try std.testing.expectEqual(Cause.target, Cause.ofSingleton(4));
}

test "a full update counts once under each of its causes" {
    var counts: Counts = .{};
    var causes: Causes = .empty;
    causes.insert(.tree);
    causes.insert(.sheets_rebuilt);
    counts.recordFull(.forced_read, causes, 1000);
    counts.recordMarked(.rendering);
    try std.testing.expectEqual(@as(u32, 1), counts.full[@backingInt(Caller.forced_read)]);
    try std.testing.expectEqual(@as(u32, 1), counts.of(.forced_read, .tree));
    try std.testing.expectEqual(@as(u32, 1), counts.of(.forced_read, .sheets_rebuilt));
    try std.testing.expectEqual(@as(u32, 0), counts.of(.rendering, .tree));
    try std.testing.expectEqual(@as(u32, 1), counts.marked[@backingInt(Caller.rendering)]);
    var buffer: [64]u8 = undefined;
    try std.testing.expectEqualStrings("tree,sheets_rebuilt", causeNames(&buffer, causes));
}

test "every generation move in the style engine names its cause (StyleEngine.moveGeneration)" {
    // GitHub #427 ([ruling walk2-1] condition 4): a site that moved the
    // generation without moveGeneration would make its full updates read
    // `generation_other`. moveGeneration's own move is the one left.
    const source = @embedFile("engine.zig");
    try std.testing.expectEqual(@as(usize, 1), std.mem.count(u8, source, "generation +%= 1"));
    try std.testing.expectEqual(@as(usize, 0), std.mem.count(u8, source, "generation += 1"));
}
