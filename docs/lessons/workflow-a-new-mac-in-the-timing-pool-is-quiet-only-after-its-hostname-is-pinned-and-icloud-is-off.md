# Workflow: A new Mac in the timing pool is ready only after its HostName is pinned and its first-boot iCloud work has stopped

**Date**: 2026-12-02
**Status** (2026-12-02, same lane): perf_bench now reads a Mac's host from its LocalHostName before `hostname -s` (window.zig `hostName`), in the window and in the journal, so an unset HostName no longer misnames a window. Pin it anyway: other tools still read `hostname`.
**Lesson**: Before a new Mac carries timed windows, check two things: `hostname -s` prints its pool name, and no first-boot iCloud or analysis daemon is using CPU. Then run an A/A of two files of one console and score it against chat.local's own A/A.

**Why**:
- **The host name.** perf_bench reads the host from `hostname -s`. The window's host check and every journal record's `host.name` use that value. macOS sets the kernel hostname from the network when `scutil --get HostName` is unset; the LocalHostName and ComputerName that `scutil` shows are not used for it.
- **First-boot work.** A Mac signed in to iCloud downloads its Photos library. mediaanalysisd then analyses it, with the VideoToolbox encoder and decoder services beside it, at normal priority. `launchctl disable` does not keep it down: launchd relaunches it on demand.

**What Happened**: Lane chat3cal1 calibrated chat3.local, a Mac mini M5 Pro, on 2026-12-01.
- **The first A/A gave up.** It passed its first quiet gate at 2:41 PM ET at load 2.99. Its default pass completed. Its memory pass then waited the full 3600 s at a load of 4 to 6 and ended with exit 5. Top of `ps`: mediaanalysisd at 140% CPU and PRI 46, started at 3:53 PM ET under a fresh pid although `launchctl print-disabled` listed it as disabled.
- **The cause** was iCloud Photos syncing an 11 GB library. The user signed out of iCloud and deleted the libraries. The next A/A then passed every gate at once, at a median load of 2.34, with photolibraryd still at about one core and PRI 4.
- **The clean A/A** (two files of one console, `--same-commit`, 7 + 9 launches) was tighter than chat.local's own A/A, tools3's control-f598cee2b. Mean |ratio - 1|: time .0081 against .0113, memory-pass steady .0018 against .0043, peak .0010 against .0029. Instructions were .0013 against .0008.
- **Two real pairs** (smalls3 and retain1) gave chat.local's verdict, and every real movement reproduced.
- **The host name was wrong all along.** On chat3, `hostname -s` printed `Mac`, a name from the network at first boot. Every journal said `"host":{"name":"Mac"}`, and the window's host check would have compared "Mac". chat and chat2 print the right names only because their network names happen to match.
- **The cores.** The M5 Pro has 6 Super and 12 Performance cores and no efficiency cores, so `taskpolicy -b` only lowers an agent's priority; it does not move it to other cores. An agent at about one core, PRI 4, moved no A/A figure.

**Fix**:
1. `sudo scutil --set HostName <name>.local` on the host, then check `hostname -s`.
2. Turn off iCloud Photos, or sign the host out of iCloud, before the first window. Check `ps -Ao pid,pcpu,pri,comm -r | head` for mediaanalysisd, photoanalysisd, VT*XPCService and corespotlightd.
3. Run a 30 s `ps` sampler inside each calibration window. It names whatever moved the load at a quiet-gate give-up.
4. Calibrate with an A/A of two `cp -Rp` copies of one console built on the host, `--same-commit`, as docs/performance.md says. Score it against chat.local's control with the same figures (mean, p90 and max of |ratio - 1| per measure). Then run one real pair that chat.local has already measured, and compare the two hosts row by row.

**Takeaway**: **A new timing host is quiet only when `hostname -s` prints its pool name and no first-boot iCloud work is running. Disabling an Apple agent does not stop it, so remove the work it does, and prove the host with an A/A of two files of one console before any window counts.**
