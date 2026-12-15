# Testing: A test-only C export that calls the engine belongs in a function only engine-linked executables analyze

**Date**: 2026-12-14
**Lesson**: A comptime `@export` at container level is emitted in every test executable that compiles its file, including the ones that link no engine. A test hook that calls into v8_wrapper.cpp must therefore be exported from inside a function that only engine-linked executables analyze, such as the agent-creation path. A comptime `@export` in a function body is made only where that function is analyzed.

**Why**: Zig analyzes lazily: an `extern fn` that nothing calls costs nothing, but an exported function is always emitted, together with everything it calls. Test executables such as the adapter's inline tests (src-v8) and src-html_core compile protocol_agents.zig without linking the wrapper. This is the test-build form of lane ab1's lesson (architecture-a-zig-export-the-wrapper-calls-is-compiled-into-every-binary-that-holds-the-adapter-so-it-may-name-no-wrapper-symbol.md). There the export cannot avoid every binary, because C++ calls it. A test hook can: only a test that makes an agent needs it.

**What Happened**: Lane oom422 (GH #469, [ruling oom422-9] condition 2) gave tests/browser four C hooks into the adapter: the engine task runner, its release, a post, and the next engine deadline. The test may not name V8 (lint-engine). They were exported under `comptime { if (builtin.is_test) @export(...) }` at the top of protocol_agents.zig. Both red runs on server2 then failed two more steps than the reds themselves: `undefined symbol: v8_test_ForegroundTaskRunner ... referenced by root.o:protocol_agents.TestHooks.engineTaskRunner` in src-html_core and in src-v8. The executables that carry the hooks' callers (tests-browser, tests-html, tests-v8) link the wrapper and were fine; the failure was only in the ones that compile the file and link no engine.

**Fix**:
1. Put the `@export`s in a function of the hook struct: `fn exported() void { comptime { @export(&engineTaskRunner, ...); ... } }`.
2. Call it from the agent-creation path's test branch: `if (comptime builtin.is_test) TestHooks.exported();` in createAgentWithYoungGeneration. Only an executable that makes agents analyzes that function, and such an executable links the wrapper.
3. Keep the hook struct a plain decl named only in that test branch, so a release build never analyzes it (flk441's lesson on test-only types).
4. Probe the language rule with the pinned Zig before relying on it, on both OSes. A 2-file scratch: one test never references the function, and links without the symbol the export calls; the other references it, and can call the export.
5. Before trusting a new export, run a step that also builds the executables that link no engine: the whole native test step, or `test-launch -Dspec=<dir>`, which builds that directory's src-* executables beside the test file.

**Takeaway**: **Where an export is declared decides which executables carry it: one at container level is in every binary that compiles the file, while one made inside a function exists only where that function is analyzed. Hang a test hook that calls the engine on the path that creates the engine.**
