# Workflow: crane-remote rewrites every "zig build" in a job's command, `zig build-exe` included

**Date**: 2026-12-16
**Lesson**: A pool job that compiles a one-off file with `zig build-exe` (or `build-lib`, `build-obj`) must not contain the text `zig build`. Put the compiler in a variable and call it through that: `Z=$HOME/crane-toolchains/zig-<pin>/bin/zig && $Z build-exe ...`.

**Why**: tmp/remote/crane-remote.sh points every build in a job at the mirror's own cache by rewriting the command text: `sed "s#zig build#zig build --cache-dir $ZIG_LOCAL_CACHE_DIR#g"` (line 346). The rewrite matches `zig build` as a substring, so `zig build-exe -O ReleaseSafe ...` becomes `zig build --cache-dir <dir>-exe -O ReleaseSafe ...`. Zig then runs the BUILD runner, which answers `info: to access the help menu: zig build -h` and `error: unrecognized argument: -O`. The pool's zig shim (`~/crane-bin/zig`) and the toolchain itself are not at fault, and calling the pinned binary by its full path does not help while the path ends in `zig` followed by ` build-exe`.

**What Happened**: Lane md1's Q5 measurement ([ruling md1-9]) needed a small Linux driver for perf_bench's instruction counter (`-Mperf_counters=tools/perf_bench/counters.zig`). Four tries failed:
- the shim's `zig build-exe -O ...` failed with "unrecognized argument: -O";
- without `-O`, it failed with "unrecognized argument: --dep";
- `~/crane-toolchains/.../zig` failed with "No such file" (the binary is under `bin/`);
- `~/crane-toolchains/.../bin/zig build-exe` failed with the same "-O" error.
Then the build-runner hint in the log pointed at the rewrite. `Z=...; $Z build-exe` worked at once.

**Fix**: Call the compiler through a variable whose expansion happens on the host: `Z=$HOME/crane-toolchains/zig-0.17.1-dev+77c319a0f0/bin/zig && $Z build-exe -O ReleaseSafe --cache-dir tmp/x-cache --global-cache-dir tmp/x-gcache ...`. Give it caches under the mirror's tmp/ and delete them at the job's end.

**Takeaway**: **A crane-remote command's `zig build` is rewritten textually: `zig build-exe` there runs the build runner. When an error mentions `zig build -h`, look at what the job's text became, not at the compiler.**
