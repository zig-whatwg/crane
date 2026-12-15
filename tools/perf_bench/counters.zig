//! perf_bench's readers of the CPU's own counts, as one module for code
//! outside perf_bench (module `perf_counters`, build.zig makeTestExe): the
//! tests' instruction-count helper, tests/support/instruction_count.zig
//! (lane count1, [ruling count1-1]). It re-exports the two readers perf_bench
//! itself uses, so a test counts with the code that times the cost suite,
//! never a copy of it. perf_bench's own build does not import this file.

/// Linux: perf_event_open(2) counters, user-space instructions and cycles of
/// a thread and, inherited, of what it starts.
pub const perf_event = @import("perf_event_linux.zig");

/// A process's figures; on macOS proc_pid_rusage's instructions and cycles.
pub const proc = @import("proc.zig");
