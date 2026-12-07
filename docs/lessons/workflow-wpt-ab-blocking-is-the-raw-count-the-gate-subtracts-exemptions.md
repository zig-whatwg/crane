# Workflow: wpt_ab's "blocking" is the raw count; the 0.1 gate subtracts the exemptions

**Date**: 2026-12-07
**Lesson**: The "blocking" figure that wpt_ab prints does not apply `tools/wpt_gate_exemptions.txt`. The 0.1 gate's figure does, so quote the gated figure whenever the subject is the gate.

**Why**: wpt_ab counts a file as blocking whenever it times out, errors, crashes or passes no subtest. That is the right count for comparing two runners. The 0.1 gate is `gate_status` in `tools/wpt_progress.py`, which turns every listed exemption into EXEMPT. So the two numbers answer different questions. On a typical day they differ by the whole exemptions list.

**What Happened**: GH #204 sized the remaining 0.1 work as "about 405 blocking files", and the user was given "about 6 weeks, low confidence" for 0.1. That figure came from a full A/B's `blocking files: base 406 tip 405` line. The triage lane recomputed it with the gate's own function, `wpt_progress.gate_status`, using the exemptions file at main. Of the 406 raw-blocking files, 404 were already exempt: needs-renderer 171, follows-majority 131, needs-decoder 84, test-bug 17, single-shipper 1. Only 2 files blocked, and one of them was a flake. The fall from 649 to 405 over four weeks therefore measured real fixes, but it said nothing about what still blocked the gate.

**Fix**:
1. For the gate, recompute from the run's journal:
   ```python
   import wpt_progress as wp
   wl = wp.load_worklist()
   wp.CRASHTESTS.update(wp.load_crashtests(wl))
   wp.EXEMPTIONS.update(wp.load_exemptions(wl))
   gated = [p for p in wl if wp.gate_status(recs[p], p) in wp.GATING]
   ```
   Alternatively, read the progress page's headline. Its regeneration applies the same exemptions.
2. When you report a raw count, label it as raw and give the gated count beside it.
3. Audit the exemptions on their own schedule, because they drift:
   - A follows-majority entry goes stale when Crane's result moves.
   - A test-bug entry goes stale when its upstream issue closes.
   - `stale_follows_majority` and the upstream issue state show both.

**Takeaway**: **"Blocking" in an A/B log is raw. The gate's number is the one with exemptions applied. Before sizing 0.1 work from a count, recompute it with `gate_status` and say which of the two numbers you are quoting.**
