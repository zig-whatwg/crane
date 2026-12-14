//! [memory_limit] The cage budget: every agent's share of V8's one
//! pointer-compression cage (GH #422, lane oom422; [rulings oom422-1,
//! oom422-2]).
//!
//! The linked V8 (15.7.112.43) keeps every isolate's heap in ONE 4 GiB
//! reservation: it is built V8_COMPRESS_POINTERS_IN_SHARED_CAGE with
//! V8_ENABLE_SANDBOX (the archive's include/v8-gn.h), so there is one
//! isolate group and IsolateGroup::CanCreateNewGroups() is false
//! (src/init/isolate-group.h:115). V8 checks each isolate against its own
//! ceiling only (src/heap/heap.cc:495 Heap::CanExpandOldGeneration); nothing
//! sums them. When the sum outgrows the cage, a page allocation fails, the
//! last-resort collection calls the asking isolate's NearHeapLimitCallback
//! once (heap.cc:1321 CollectAllAvailableGarbage), the retry fails again and
//! V8 ends the process (src/heap/heap-allocator.cc:537 "CALL_AND_RETRY_LAST").
//! Measured (lane oom422, both OSes, 3 of 3 runs each): four Browsers that
//! each hold 1 GiB - each under its own 1400 MiB ceiling - end the process
//! at the fourth, #418's callback installed and called. No callback can save
//! that allocation: it has to succeed, and no other agent's memory can be
//! freed in time.
//!
//! Chrome has no in-process answer to copy: a renderer process has a cage of
//! its own (V8 BUILD.gn:672, the shared cage per process; the sandbox needs
//! it, BUILD.gn:776), every isolate in it is sized by gin
//! (gin/isolate_holder.cc getDefaultIsolateParams: ConfigureDefaults, up to
//! the whole 4 GiB), and an exhausted cage crashes that renderer and its
//! tabs (Blink v8_initializer.cc ReportV8OOMError: OOM_CRASH). Crane runs
//! every Browser in one process, so the cage is never allowed to fill: each
//! agent's heap ceiling is a GRANT from this budget, and the grants never
//! sum past it. V8 enforces each ceiling (Heap::CanExpandOldGeneration;
//! Heap::MaxReserved), so heap growth cannot exhaust the cage. An agent that
//! needs more asks at its ceiling, in its NearHeapLimitCallback
//! (memory_limit.zig), and one the budget cannot hold is the agent that
//! asked: it is killed as #418 kills an agent at its own limit (HTML 8.1.4.5
//! "Killing scripts"), and its Browser crashes as a Chrome renderer would.
//!
//! A grant is what the agent can commit next, never more:
//! - its old generation's ceiling, which starts at V8's own ceiling while
//!   less than a quarter of the budget is granted - the process's first
//!   agent, so a process with one Browser pages exactly as before: under a
//!   lower ceiling V8 clamps its next collection halfway to the ceiling and
//!   the global limit, twice the ceiling, the same way
//!   (heap-controller.cc:184-207 BoundAllocationLimit), and each ask at a
//!   ceiling is a last-resort collection that also clears the compilation
//!   cache (heap.cc:1265 FreeCachesOnMemoryPressure): at a 128 MiB start the
//!   perf suite's streams.reader ran 36% more instructions (lane oom422,
//!   Linux job 5bc7bd0b5) - and at `floor_old_bytes` after (an idle Browser
//!   holds about 1 MiB), doubling at each ask, up to the agent's own cap;
//! - its young generation at its current semispace and one growth step: V8
//!   cannot cap the young generation after the isolate is made
//!   (ResourceConstraints is read once, heap.cc ConfigureHeap), but grows it
//!   only at a collection, by semi_space_growth_factor 2 from 1 MiB
//!   (heap.cc:3752 ExpandNewSpaceSize, heap.cc:4944-4951 ConfigureHeap), so a collection's epilogue charges the next
//!   step before V8 can take it - and an agent whose step cannot be charged
//!   is the asker.
//! A grant comes back at the agent's end, and - when more than three
//! quarters of the budget is granted - after a full collection that leaves
//! the ceiling four times the live heap or more.
//!
//! Several cages (one isolate group per Browser) would be Chrome's shape but
//! not its blast radius - an exhausted group still ends the process - and
//! need a V8 rebuild without the shared cage: a 0.2 capacity question, not
//! built (docs/lessons/architecture-one-shared-pointer-compression-cage-is-
//! one-budget-not-one-limit-per-agent.md).

const std = @import("std");
const builtin = @import("builtin");
const young_generation = @import("young_generation.zig");

pub const mib: usize = 1024 * 1024;

/// V8's pointer-compression cage (15.7.112.43 include/v8-internal.h:167
/// kPtrComprCageReservationSize).
pub const cage_bytes: usize = 4096 * mib;
/// The read-only space's reservation at the cage's base (gni/v8.gni:270
/// v8_contiguous_compressed_ro_space_size_mb; isolate-group.cc
/// IsolateGroup::Initialize).
pub const read_only_bytes: usize = 16 * mib;
/// What no grant covers: the page pool's large pages (max_large_page_pool_size
/// 32 MB, src/flags/flag-definitions.h), the cage's fragmentation under large
/// objects, a killed agent's unwinding raises (memory_limit.zig: 4 x 16 MiB)
/// and what V8 allocates past its ceiling on purpose (AlwaysAllocateScope).
pub const headroom_bytes: usize = 256 * mib;
/// The budget of a process: 3,824 MiB.
pub const production_capacity: usize = cage_bytes - read_only_bytes - headroom_bytes;

/// The old generation's ceiling an agent starts at once a quarter of the
/// budget is granted, and the least a ceiling is lowered to: 6 MiB, so that
/// after a first agent at V8's own ceiling the budget still admits 200 idle
/// agents ([ruling oom422-1]).
pub const floor_old_bytes: usize = 6 * mib;
/// V8's own old-generation ceiling when the isolate is given none: 700 MB
/// times kSystemPointerSize / 4 (15.7.112.43 heap.cc ConfigureHeap), 1400 MiB
/// on 64-bit - an agent's cap without an AgentOptions.memory_limit.
pub const v8_default_old_bytes: usize = 1400 * mib;
/// The least a grant at an ask is worth making: less, and the agent is the
/// asker the budget cannot hold.
pub const min_raise_bytes: usize = 4 * mib;
/// V8's first semispace: DefaultMinSemiSpaceSize's 512 KiB raised to 1 MiB
/// unless --optimize-for-size (15.7.112.43 heap.cc:4944-4951 ConfigureHeap;
/// young_generation.zig min_semispace_bytes).
pub const initial_semispace_bytes: usize = young_generation.min_semispace_bytes;
/// V8's semi_space_growth_factor (flag-definitions.h; at least 2).
pub const semispace_growth: usize = 2;
/// The young generation of the scavenger's heap: two semispaces and a new
/// large-object space of one semispace's capacity (heap.cc
/// ExpandNewSpaceSize: new_lo_space()->SetCapacity(TotalCapacity());
/// Heap::MaxReserved).
pub const young_spaces: usize = 3;
/// NormalPage::kPageSize: semispace capacities are whole pages.
pub const page_bytes: usize = 256 * 1024;

/// Whether an agent starts, and grows, at V8's own ceiling: less than a
/// quarter of the budget is granted (the process's first agent).
pub fn generousAllowed(granted: usize, capacity: usize) bool {
    return granted < capacity / 4;
}

/// Whether the budget is under pressure: three quarters of it or more is
/// granted, and full collections give back what a ceiling holds far above
/// its live heap.
pub fn underPressure(granted: usize, capacity: usize) bool {
    return granted >= capacity / 4 * 3;
}

/// The old generation's ceiling an agent starts at: `cap` is its own
/// (AgentOptions.memory_limit, or V8's).
pub fn startOld(cap: usize, granted: usize, capacity: usize) usize {
    return @min(cap, if (generousAllowed(granted, capacity)) v8_default_old_bytes else floor_old_bytes);
}

/// The ceiling an agent at `current` asks for: twice it, and V8's own while
/// the budget allows - never past `cap`.
pub fn raiseTarget(current: usize, cap: usize, granted: usize, capacity: usize) usize {
    if (current >= cap) return current;
    var target = current *| 2;
    if (generousAllowed(granted, capacity)) target = @max(target, v8_default_old_bytes);
    return @min(cap, target);
}

/// The young generation's charge: what it can commit before V8 can grow it
/// again - its spaces at one growth step past `semispace` (the semispaces'
/// current capacity), never past `max_young` (its share of V8's
/// MaxReserved).
pub fn youngCharge(semispace: usize, max_young: usize) usize {
    const max_semispace = max_young / young_spaces;
    return @min(max_semispace, semispace *| semispace_growth) * young_spaces;
}

/// A semispace capacity as V8 reports it - allocatable bytes, a little under
/// its pages - back in whole pages.
pub fn semispacePages(capacity: usize) usize {
    return std.mem.alignForward(usize, capacity, page_bytes);
}

/// The young generation's charge of an agent just made: V8 starts every
/// semispace at `initial_semispace_bytes`. `max_young` is the build's
/// (young_generation.zig), or V8's own when the build sets none.
pub fn startYoung(max_young: usize) usize {
    return youngCharge(initial_semispace_bytes, max_young);
}

/// The young generation's most, for this build: what young_generation.zig
/// gives every isolate, or V8's scavenger default (heap.cc
/// DefaultMaxSemiSpaceSize: 32 MiB semispaces on 64-bit) when it gives none.
pub fn buildMaxYoung() usize {
    const bytes = young_generation.maxYoungGenerationBytes(young_generation.limit);
    return if (bytes != 0) bytes else 32 * mib * young_spaces;
}

/// How many idle agents - each at its start, nothing grown - the budget
/// admits one after another: the admission the policy promises (the ruling's
/// bar is 200).
pub fn idleAdmission(capacity: usize, max_young: usize) usize {
    var granted: usize = 0;
    var admitted: usize = 0;
    const young = startYoung(max_young);
    while (true) {
        const generous = startOld(v8_default_old_bytes, granted, capacity) + young;
        const floor = @min(v8_default_old_bytes, floor_old_bytes) + young;
        if (granted + generous <= capacity) {
            granted += generous;
        } else if (granted + floor <= capacity) {
            granted += floor;
        } else break;
        admitted += 1;
    }
    return admitted;
}

/// One budget: its capacity, what is granted of it, and how many asks it
/// refused. Shared by every agent of the process, from every thread, without
/// a lock: a grant is one compare-and-swap.
pub const Budget = struct {
    capacity: std.atomic.Value(usize),
    granted: std.atomic.Value(usize) = .init(0),
    refusals: std.atomic.Value(usize) = .init(0),

    pub fn grantedBytes(self: *const Budget) usize {
        return self.granted.load(.monotonic);
    }

    pub fn capacityBytes(self: *const Budget) usize {
        return self.capacity.load(.monotonic);
    }

    /// Take all of `bytes`, or nothing: whether it was taken.
    pub fn take(self: *Budget, bytes: usize) bool {
        return self.takeUpTo(bytes, bytes) == bytes;
    }

    /// Take `want`, or as much of it as is free if that is `at_least` or
    /// more: what was taken, 0 when refused (a refusal is counted).
    pub fn takeUpTo(self: *Budget, want: usize, at_least: usize) usize {
        if (want == 0) return 0;
        var granted = self.granted.load(.monotonic);
        while (true) {
            const capacity = self.capacity.load(.monotonic);
            const free = capacity -| granted;
            const amount = @min(want, free);
            if (amount == 0 or amount < at_least) {
                _ = self.refusals.fetchAdd(1, .monotonic);
                return 0;
            }
            granted = self.granted.cmpxchgWeak(granted, granted + amount, .acq_rel, .monotonic) orelse return amount;
        }
    }

    /// Give `bytes` back.
    pub fn give(self: *Budget, bytes: usize) void {
        if (bytes != 0) _ = self.granted.fetchSub(bytes, .acq_rel);
    }
};

/// The process's budget: V8's one isolate group has one cage.
// process-wide: V8's pointer-compression cage is one per process (one isolate group: V8_COMPRESS_POINTERS_IN_SHARED_CAGE), shared by every Browser's and worker's isolate on every thread; its fields are atomics, a grant one compare-and-swap, and its capacity is written only by the test-build hook below, which a test calls while it alone makes agents.
var budget: Budget = .{ .capacity = .init(production_capacity) };

/// The process's budget.
pub fn process() *Budget {
    return &budget;
}

// The test-build hook (the ruling's): two tests run the budget at a small
// capacity, so they fill it without filling 4 GiB, and restore it after;
// every other test, and every build that is not a test, keeps the production
// budget. C symbols, so a test of the Browser - which reaches no adapter
// module - can call them; nothing but a test build has them.
comptime {
    if (builtin.is_test) {
        @export(&testSetCapacity, .{ .name = "crane_test_set_cage_budget_capacity" });
        @export(&testGranted, .{ .name = "crane_test_cage_budget_granted" });
        @export(&testIdleAdmission, .{ .name = "crane_test_cage_budget_idle_admission" });
    }
}

/// Set the budget's capacity; the one it had. 0: the production capacity.
fn testSetCapacity(bytes: usize) callconv(.c) usize {
    return budget.capacity.swap(if (bytes == 0) production_capacity else bytes, .acq_rel);
}

/// What is granted now.
fn testGranted() callconv(.c) usize {
    return budget.grantedBytes();
}

/// How many idle agents the PRODUCTION budget admits, with this build's
/// young generation.
fn testIdleAdmission() callconv(.c) usize {
    return idleAdmission(production_capacity, buildMaxYoung());
}
