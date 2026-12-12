# Testing: A leak check that only warns, or that skips a kind of owner, hides every leak behind it

**Date**: 2026-12-10
**Lesson**: A leak report fails no test if it logs at warn, or if it never runs for one kind of owner. Each gap hides a whole class of leaks, and they pile up unseen. Make the report an error in test builds, cover every owner, and turn the leaks it then finds into a ratchet instead of a red tree.

**Why**: A test build's BrowserScope checked its heap at its end in two ways:
- A Browser's scope logged its State blocks and Instance slots still alive at warn. The test runner counts only errors, so no test failed.
- A scope that is no Browser's (the standalone runtime's, or one a test makes for itself) did not report its State blocks or slots at all. Only satellite and general blocks were ever errors.

The bug-finding WPT run counted the Browser line, so leaks in WPT pages were caught. Leaks that only unit tests reached were not.

**What Happened**: Lane rfail1 (GH #313) found a Window's 944 B internal state leaking on a failed Browser.init. The sweep test could not see it: it was a State block, logged at warn. GH #317 counted what every test left, with a measurement patch that turned every non-empty scope end into an error:
- 8 tests left blocks at a Browser's end, and they had done so for months. Four causes:
  - A cleanup coordinator whose list could not grow (out of memory) dropped a deferred storage release, by design ("keeps the storage until its Browser ends"). The dropped releases matched the leaked Locations exactly, in 5 tests.
  - An iframe freed by the Browser's final sweep ran its state's deinit, not its own, and only its own released the frame's integration record: the arena that once freed that block wholesale is a per-block heap now.
  - Two tests ended objects they made with a destructor instead of a free, or freed a slot by hand and left its State block.
  - GH #323 was found by the same count: a Window realm undone after its host made the Window never gave the Window back.
- 214 tests (tests-dom 106, tests-runtime 61, tests-html 34, tests-v8 11, src-dom 2) left platform objects in standalone scopes.

**Fix**:
- The Browser's-end summary line is an error in test builds, with its text unchanged, so the bug-finding gate's count stays as it was.
- A standalone scope logs its own leak line.
- The test runner fails the test that logged it, unless tools/scope_leak_baseline.txt lists that test.
- The list was generated from a Linux and a macOS run with the list ignored. It is regenerated only downward (`zig build scope-leak-baseline -- --update`), and the tool refuses, by name, any test the list lacks.
- The 8 Browser-scope leaks were fixed, not listed: the coordinator marks the slot with a spare lifecycle bit and walks its scope's slots at the teardown's end, with no allocation; the iframe's state releases the integration when the element's deinit did not; the two tests free what they make.

**Takeaway**: **Before trusting a leak check, ask two questions: does it fail the test, and does it run for every kind of owner? A warning nobody counts, or an owner nobody checks, is a blind spot that collects leaks. Close it, measure what was hiding there, fix what you can, and ratchet the rest down.**
