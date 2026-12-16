# Architecture: A driver that looks between turns must queue its look or name its deadline

**Date**: 2026-12-15
**Lesson**: Once every event loop sleeps until its next timer, idle period, engine task or post, a driver that spins the loop for a goal of its own can no longer count turns or read a clock between them: what changes its goal must reach the loop as a task, a post or a deadline. A "look after the tasks I queued" is a task queued behind them; "stop at my deadline" is the spin's next look (`SpinGoal.next_look`), which bounds the turn's wait.

**Why**: A millisecond cap on every wait made every loop turn a thousand times a second. That was the console's real clock: its "two looks" after an input and its evaluation and load deadlines were all read between turns, and a thousand turns a second made them prompt. Remove the cap and nothing wakes the loop to read them. GH #138 kept the cap for every loop but BrowserHost's (`sleeps_when_idle`); the console paid about 2.5% of a core at its prompt (GH #201).

**What Happened**: Lane idle2 removed the opt-in so every loop sleeps. The red tests counted, not timed. An idle console's exit spin turned 934 times in a second on main. With every loop asleep and the console unchanged, an evaluation whose deadline was 300 ms waited until the test's 30 s give-up fired. A second test passed only because the idle stretch's memory release woke the loop 200 ms later: the turn count alone hid the lost wake. The fixed test records what the loop ASKED to sleep (EventLoop.before_wait's wait_ns, a computed count, no clock read), and that exposes it.

**Fix**:
1. `Context.SpinGoal.next_look`: the goal's own next time to be asked, which `spinEventLoopUntil` takes as each turn's wait bound. The console returns its evaluation's or load's deadline.
2. The look after an input is a task the console queues (`Console.queueLook`) behind the tasks the input queued. The loop runs its queue in order (EventLoop.drainTasks), so when the look has run, so have they.
3. Every loop's step-4 cap is `waitCapMs` (a millisecond only while fetches are in flight or the engine has background work); the opt-in is gone.
4. Tests whose spin goal another thread meets with no post must post or notify (tests/html/conc1's other-Browser look now notifies the sink).

**Takeaway**: **A goal polled between turns is a hidden busy loop. Make what moves it a task, a post or a deadline the spin knows, and test the wake by what the loop asked to wait, not by how often it turned: another wake-up nearby makes a lost one look fine.**
