# Architecture: Deleting a file's inline tests can delete its only callers

**Date**: 2026-12-11
**Lesson**: When a file's tests go away, through a migration, a cleanup or a move, check whether anything else still calls its functions. If nothing does, the code is now unreferenced: Zig never analyses it again, no gate tests it, and an audit later reports bugs in it as if it ran.

**Why**: In Zig a function nothing references is never analysed, and `std.testing.refAllDecls` in a module root reaches only the declarations it names, not the methods of a type it re-exports. For code no product path calls, the inline tests are the only callers. When they go, the code still sits in the tree and "builds", but nothing compiles its bodies, so nothing tests them.

**What Happened**: src/encoding/buffer_pool.zig (DecodeBufferPool and EncodeBufferPool) came in on 2025-11-08 with five inline tests and no other caller. Commit bd11e9228 (2025-11-14, "Remove inline test blocks from source files") deleted the tests from 198 files and did not move these to tests/. From then on the pools were exported from src/encoding/root.zig and called by nothing. Later, lane crash330's audit of owner-allocator frees found a leak in them (GitHub #407): decodeWithPool and encodeWithPool allocate `output`, then call `try self.release(buffer)`, and nothing frees `output` if that release fails. Lane bufpool1's red test showed the following.
- That path cannot fail. infra.List holds 4 items inline and its heap block starts at 8. acquire removes one item or runs only on an empty pool, so release's append always fits without allocating.
- release called directly does leak the fifth buffer, at the list's move to the heap.
- Both functions also silently truncate any input whose output is longer than the pool's buffer.

A caller search over the whole tree, ignored files included and nothing piped through head, found only the re-exports, so the integrator ruled to delete the pools rather than repair them.

**Fix**:
1. Before deleting a file's tests, or when you find code whose tests were deleted, grep each of its public names across src/, tests/, tools/ and docs/, with no `| head`. Count the hits that are not the file itself, its re-exports or its tests.
2. If that count is zero, delete the code with its re-exports, in a commit that says how you proved nothing calls it. Do not repair it. If the code is worth keeping, move the tests to tests/ in the same commit, so the compiler goes on checking the bodies.
3. When an audit reports a defect in code nothing calls, the first fix to propose is removing it, with the caller search as the evidence.

**Takeaway**: **A file's inline tests can be its only callers: when they are deleted, the code stops being compiled and tested, so grep its callers and delete the code or move the tests.**
