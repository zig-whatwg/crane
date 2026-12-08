# Workflow: A release change is proven by a dry run of its own commit

**Date**: 2026-12-07
**Lesson**: A change to how the nightly builds, strips, packages or links is proven only by running the nightly on that change, on the real hosts, before it merges: `crane_release nightly --dry-run --commit=<sha>` with the commit pushed where both build hosts can fetch it. Unit tests pin the tool's own logic; they cannot see what the hosts' programs do with a 350 MB Zig-linked binary.

**Why**: The nightly fetches `main` (and the macOS host fetches the commit by SHA from GitHub), so before `--commit` a release change could be exercised end to end only after it had merged - the next 2:00 AM run was its first real test, with a failed nightly as the price of any mistake.

**What Happened**: Lane infra1 batch 3a (queue 268, #116) passed its unit tests and both native gates, then needed four dry runs on 12-07 (server1 + chat.local, each in a server1 window); the first three each failed on a host program no test touches: (1) the pinned `zig objcopy --strip-all --extract-to` answered "error: unimplemented" on both Linux binaries, and the host's GNU objcopy cannot read aarch64 ELF; (2) Apple's `strip` refuses a Zig-linked Mach-O ("symbols referenced by indirect symbol table entries that can't be stripped") with -S, -x or no option; (3) `zig cc` with an explicit macOS target finds no SDK framework, so the C consumer of the library could not link on macOS; and (4) sentry-cli's `debug-files check` reads a file, not a `.dSYM` bundle directory. Each fix was tested by hand on the host against the failed run's own binaries before the next run ([rulings infra1-13, infra1-14, infra1-15]: llvm-objcopy 21 on Linux, no strip on macOS, the system cc for the macOS consumer, the dSYM's DWARF file for Sentry). The fourth run was clean: four targets, twelve assets, the consumer ran 42 everywhere, four debug files on Sentry.

**Fix**: `nightly --dry-run --commit=<full sha>` (accepted only with --dry-run); the integrator pushes the lane tip to a throwaway branch (dryrun/release-layout) and deletes it after; the dry run runs inside a window on server1 so its release builds take no slot and nothing else builds beside the ~13 GB library link.

**Takeaway**: **Before a release change merges, run the release on it: the tools that strip, sign and link are the hosts', and only a real run asks them.**
