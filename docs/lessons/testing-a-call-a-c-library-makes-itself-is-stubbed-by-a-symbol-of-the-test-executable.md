# Testing: A call a C library makes itself is stubbed by a symbol of the test executable

**Date**: 2026-12-09
**Lesson**: When the behaviour under test is a libc call that a statically linked C library makes on its own (curl's getaddrinfo), no adapter of Crane's is on the path, so the test's seam is a symbol: the test file exports the function, the library's reference binds to it, and it forwards everything it does not handle to the definition it replaced. Three details decide whether that builds and stays correct on every gate.

**Why**: The rule that a test reaches platform code only through the testing adapter assumes Crane's code makes the call. curl resolves a host name inside curl_multi_perform, from its own threads, and Crane never sees the name. Chrome's tests stand in at the same place: net/dns/host_resolver_proc.h's HostResolverProc is "a getaddrinfo()-like procedure ... used by tests to control the underlying resolutions", with the system resolver as "the final fallback".

**What Happened**: Lane dns1 (GH #231) held one host's lookup in a stub to show that another transfer still completes. The stub took three tries to build everywhere:
1. On aarch64 macOS the red did not compile: `@ptrCast increases pointer alignment` - a function pointer from `dlsym` (`*anyopaque`, align 1) needs `@alignCast` (a function's alignment there is 4; on x86-64 Linux it is 1, so Linux compiled it).
2. Under -Dsanitize-thread on Linux, ThreadSanitizer's runtime is linked into the executable and its own `getaddrinfo` is a weak alias of its interceptor, which the stub's strong definition replaces. The interceptor hides getaddrinfo's internal malloc and free from the race detector (tsan_interceptors_posix.cpp), so the stub must forward to it, not to libc: it is still reachable as `__interceptor_getaddrinfo`. A weak `@extern` of that name, meant to be null in plain builds, did not link: Zig's linker refused the undefined symbol, weak or not ("undefined symbol: __interceptor_getaddrinfo").
3. So the name is reached only under `builtin.sanitize_thread`, a comptime fact of the build; elsewhere `dlsym(RTLD_NEXT, ...)` gives the next definition after the executable's (libc's, or a macOS sanitizer library's interposed one), never the stub again.

**Fix**:
1. Export the function from the test file with the C signature std.c declares for it, and handle only names no other test uses (here RFC 6761 `.test` names); forward the rest unchanged.
2. Find the forward target once: `__interceptor_<name>` when `builtin.os.tag == .linux and builtin.sanitize_thread`, else `dlsym(RTLD_NEXT, "<name>")`; `@ptrCast(@alignCast(...))` the result; panic if it is the stub itself.
3. Give the stub a per-test record (begin, release, end) that every test resets and leaves open, and make each test wait at its end until no thread is inside the stub, so the launcher's shuffled batches and the process's end never find a call still held.

**Takeaway**: **Stub a C library's own libc call with an exported symbol of the test executable - forward to `__interceptor_<name>` under TSan on Linux (named only when `builtin.sanitize_thread`), else to `dlsym(RTLD_NEXT)` with `@alignCast` - and leave the stub open at every test's end.**
