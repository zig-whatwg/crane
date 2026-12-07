// The C++ runtime's one-time-initialization guards under ThreadSanitizer on
// Linux, for an artifact that links the C++ library's runtime through the kit
// (boringssl_build.zig `linkRuntime`) - a network test that links BoringSSL
// without the engine.
//
// A thread-sanitized artifact (-Dsanitize-thread; the root build.zig's
// instrumentForThreadSanitizer) links Zig's static ThreadSanitizer runtime,
// whose interceptors DEFINE __cxa_guard_acquire/release/abort
// (tsan_interceptors_posix.cpp: it models a function-local static's one-time
// initialization as a lock), and Chromium's libc++_chromium.a, whose
// libc++abi member cxa_guard.o defines them too. BoringSSL's references (a
// function-local static in libpki) loaded cxa_guard.o from the archive, and
// the runtime's interceptor object then made the three duplicate symbols
// (ld.lld). These WEAK definitions are what those references resolve to
// while the archives are read - a defined symbol loads no archive member, so
// cxa_guard.o is never loaded - and the runtime's strong definitions replace
// them in the final link: the runtime's guards, as Zig's own C++ library
// gets under the sanitizer. The engine adapter's v8_wrapper.cpp does the same
// for an artifact that links the engine (CRANE_V8_WRAPPER_APART_FOR_TSAN).
//
// They exist only where the module that compiles this file is instrumented
// on Linux: elsewhere the file compiles to nothing, and the archive's guards
// are the program's. They are never called (an instrumented artifact always
// links the runtime); if one ever is, it traps. macOS links the runtime as a
// dylib, which defines nothing in the executable.

#if defined(__linux__) && defined(__has_feature)
#if __has_feature(thread_sanitizer)
#define CRANE_TSAN_GUARDS 1
#endif
#endif
#if defined(__linux__) && defined(__SANITIZE_THREAD__)
#define CRANE_TSAN_GUARDS 1
#endif

#if defined(CRANE_TSAN_GUARDS)
__attribute__((weak)) int __cxa_guard_acquire(__UINT64_TYPE__ *guard) {
    (void)guard;
    __builtin_trap();
}
__attribute__((weak)) void __cxa_guard_release(__UINT64_TYPE__ *guard) {
    (void)guard;
    __builtin_trap();
}
__attribute__((weak)) void __cxa_guard_abort(__UINT64_TYPE__ *guard) {
    (void)guard;
    __builtin_trap();
}
#else
// ISO C requires a translation unit to declare something.
typedef int crane_tsan_guards_unused;
#endif
