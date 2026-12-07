# Debugging: A fault inside a fault handler spins forever on macOS while its signal is blocked

**Date**: 2026-12-06
**Lesson**: A fault handler runs with its own signal blocked, unless it was installed with SA_NODEFER. If the handler then faults on that same signal (an unsupported instruction, a bad read while unwinding), Linux kills the process. macOS leaves the signal pending and returns the thread to the faulting instruction, which faults again, forever: one core at 100%, state R, no output. So every fatal path first gives the fatal signals back their default actions and UNBLOCKS them, and it bounds its remaining work with a deadline.

**Why**: Zig std's segfault handler (`std.debug.attachSegfaultHandler`) and Crane's (tools/crash_handler.zig) both install with SA_RESETHAND, not SA_NODEFER. SA_RESETHAND makes the signal's next delivery take its default action, but only once it is delivered. A signal that stays blocked is never delivered. On Linux, a synchronous fault on a blocked or ignored signal forces the default action (the kernel's forced-signal path unblocks it). On XNU, the BSD signal derived from the Mach exception stays pending in the thread's mask, the exception returns, and the instruction runs again.

**What Happened**: Lane keepdrop1 froze a gc_bench on chat3 (Apple M5 Pro) with the default, native CPU target. crane-pool then ran it on chat.local (Apple M4 Pro):
- It printed "Illegal instruction at address 0x101fef8ec" and spun for 3 h 28 min, holding chat.local's window queue.
- Lane infra1 reran that binary on chat.local, bounded and killed by pid. `sample` put all 3670 samples at one pc: main -> heap.SafeAllocator.newAllocEntry (the first SIGILL) -> _sigtramp -> debug.handleSegfaultPosix -> defaultHandleSegfault -> writeCurrentStackTrace -> debug.StackIterator.next+236.
- `lldb` disassembled that pc as `umin x8, x8, x9`, a FEAT_CSSC instruction the M5 has and the M4 lacks. The native build had put it into Zig std's own unwinder. Nothing was symbolizing a huge binary. The handler re-executed one instruction for three and a half hours.
- The same spin follows any same-signal fault inside a handler. tests/cli/fatal_bound_test.zig makes one with a corrupted frame pointer (the unwinder reads it), and a hang with another thread holding stderr's lock.

**Fix**: Lane infra1, queue 254, [ruling infra1-4]:
1. tools/crash_handler.zig `unblockFatalSignals` is the first step of every fatal path: SIGSEGV, SIGABRT, SIGBUS, SIGILL, SIGFPE, SIGTRAP and SIGALRM get SIG_DFL and are unblocked (sigaction and sigprocmask, both async-signal-safe).
2. After the crash log entry and the opt-in report, `armFatalDeadline` arms alarm() before the banner and the symbolized trace: 30 s for the CLI and console, 15 s for the pool tools. The record comes first.
3. The pool tools keep Zig std's output through `BoundedStdHandler(15)`, as both `debug.handleSegfault` and `panic`: gc_bench, perf_bench, and the production and bug-finding WPT runners.
4. The root cause, a binary that moves between hosts built for one host's CPU, is queue 255: pool builds on macOS are -Dcpu=apple_m1 by default.

**Takeaway**: **Unblock the fatal signals at the top of a fault handler, and give its tail a deadline. On macOS a same-signal fault inside the handler is otherwise an infinite loop that looks like slow symbolization. Sample the process before theorising: the pc said which instruction.**
