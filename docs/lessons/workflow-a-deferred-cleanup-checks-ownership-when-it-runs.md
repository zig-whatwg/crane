# Workflow: A deferred cleanup checks ownership when it runs, not when it was armed

**Date**: 2026-12-04
**Lesson**: A cleanup that waits for a quiet moment must check, at the moment it runs, that the thing it deletes is still its own, because a shared, reusable resource can change hands while it waits.

**Why**: Warm build slots (w1-w8) are reused: when a lane ends, the next lane claims the same mirrors so its first build is incremental. The release step deletes the slot's build output and frozen runners on every host. It took only a slot number, so it deleted whatever was there, whoever held the slot.

**What Happened**: A lane that had merged deferred its slot release until the pool hosts were idle, and armed a waiter to run it. The integrator gave the slot to the next lane about five hours earlier. When the hosts went quiet, the waiter ran `warm-slot.sh release 3`. It deleted the new lane's frozen A/B base and tip runners on the Linux host and its macOS build output, then marked the slot free under the new lane. The new lane lost about two hours of freezes and one build gap on the busiest host.

**Fix**:
1. `warm-slot.sh release <N> <lane>` now requires the lane's name, and refuses with "w<N> is not held by <lane>" unless that lane holds the slot at that moment. A bare `release <N>` is refused too.
2. The shared lane brief says the release is a lane's LAST act, run directly, never from a deferred or background waiter.

**Takeaway**: **Any delete of a shared, reusable resource names its expected owner and is refused when the owner has changed; "later" must re-check "still mine".**
