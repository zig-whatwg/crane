# Debugging: A SIGTRAP with no output is a C sanitizer trap - read the host's crash report and the brk immediate

**Date**: 2026-11-29
**Lesson**: When the production WPT runner dies with `.signal = .TRAP` and prints nothing, the stack is already on the pool host: macOS writes `~/Library/Logs/DiagnosticReports/wpt_runner-<date>-<time>.ips` for every crash, symbolicated, and the trapping instruction's `brk` immediate says which check failed.

**Why**: The production runner builds its C and C++ (v8_wrapper.cpp, the C libraries) at ReleaseSafe's own sanitizer, `sanitize_c = .trap`: a failed UBSan check is an inline `brk #0x55NN` with no runtime and no message, so neither the runner's crash line nor the log names it. A Zig panic or a V8 fatal error prints its own message first; a trap prints nothing. Clang encodes the failed check in the immediate's low byte (its SanitizerHandler order): `0x00` signed add overflow, `0x15` signed sub overflow, `0x16` type mismatch - a null or misaligned pointer or reference, the `handle->Get()` of an empty V8 handle among them. Zig's own `@trap()` is `brk #0x1`.

**What Happened**: crane/fx1-responsive-create-amplified-cost.html crashed the production runner 2 of 3 runs in lane gatefix1's repeat=3 scan on chat2 (2026-11-29) with only `!!! crashed on [119] ... (.{ .signal = .TRAP })`. chat2's DiagnosticReports held `wpt_runner-2026-11-29-011707.ips` and `-013211.ips`: both EXC_BREAKPOINT on the main thread, `v8_Object_GetPrototypeV2 + 360` called from `legacy_factory_functions.Callback(.image).callback` under `new Image()`. `dwarfdump --uuid` on the lane's runner matched the reports' `slice_uuid`, and `lldb --batch -o "disassemble -n v8_Object_GetPrototypeV2"` showed `+360: brk #0x5516` - type mismatch - reached from the `cbz` on the Global's slot word: the handle was empty (lane crashfx1: a borrowed, droppable node wrapper slot that a scavenge emptied; docs/lessons/architecture-a-borrowed-wrapper-is-droppable-read-it-before-the-next-allocation.md).

**Fix**:
1. On the host the crash ran on: `ls -t ~/Library/Logs/DiagnosticReports/wpt_runner-*.ips | head` (through `crane-pool.sh on <mirror>`), fetch the reports with `crane-pool.sh fetch`, and read the faulting thread (`faultingThread`, its `frames` with `imageOffset` and `symbol`) - a small `python3 -I` over the JSON after its first line.
2. Check the report is of your binary: `dwarfdump --uuid <runner>` against the report's `slice_uuid`.
3. Disassemble the top frame and find the instruction at its offset: `brk #0x55NN` names the check; follow the branch that jumps there back to the value it tested.
4. On Linux there is no report: run the bug-finding runner (full sanitizer, a message with file and line) or keep a core.

**Takeaway**: **A silent TRAP from the production runner is a sanitizer check, and its stack is in the host's DiagnosticReports. Read the `.ips`, match the UUID, and decode `brk #0x55NN`: 0x16 is a null or misaligned reference - usually an empty handle.**
