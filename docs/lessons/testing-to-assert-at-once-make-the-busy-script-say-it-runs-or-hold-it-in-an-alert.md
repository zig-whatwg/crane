# Testing: To assert "answered while another tab's script holds the thread", make that script say it runs, or hold it in an alert - never sleep and then time the answer

**Date**: 2026-12-14
**Lesson**: A test that claims a command is answered "at once" while a script holds the Browser's thread proves it by ORDER: the busy script logs before it loops (`console.log('looping'); while (true) {}` - Runtime.consoleAPICalled reaches the client while the loop runs), the command's answer comes after that log, and the busy script's own evaluate is still unanswered after it. A script that must be running when a command arrives, but must then finish, waits in an `alert` the test answers (Page.javascriptDialogOpening says it is there). A script that a stop must end loops forever, so only the stop can end it.

**Why**: The old form - send the loop, `sleep(300)`, send the command, expect its answer within 1000 ms - bets twice on the host's speed. On a loaded pool host the loop may not have started after 300 ms (the test then exercises nothing, or a navigation commits before the loop and the looping evaluate never answers), and the answer may take longer than 1000 ms though nothing is wrong. V8's inspector sends a console call as it is made (v8_wrapper.cpp, Channel::sendNotification forwards at once), so the log is a reliable "it runs now" event. A busy loop timed with `Date.now()` (run 1.5 s, abort it 0.4 s in) is the same bet in the page.

**What Happened**: Lane count1 B2 converted tests/devtools/hung_tab_test.zig (14 tests, about 70 answer windows of 1-10 s and 13 sleeps) to these events, with every wait a give_up limit. Two other shapes came up on the way:
- a deadline the PRODUCT measures (ScriptAbort's 1 s microtask bound) went onto the Browser's clock, and the test runs on the virtual clock, lets twice the bound of host time pass, finds the chain still running, then moves the clock and asks again (hung tab 11);
- turning a timed absence check (`!waitFor(x, 2000)`) into a give-up wait makes it a 60 s wait. An absence check keeps its own counted window, or better, waits for the event that ends the possibility (the reporter's `reporter-done` file) and then checks once.

**Fix**:
1. "It runs now": a log line from the script before it loops or waits, read as an event.
2. "It runs when the command arrives, then finishes": an alert the test answers after the command.
3. "Only X ends it": a loop with no end of its own.
4. Never an upper bound on the answer: a give-up (tests/support/give_up.zig) at 60 s.

**Takeaway**: **Order the test with the page's own events - a log before the loop, an alert as a hold, a loop with no end - and let only a give-up bound the wait.**
