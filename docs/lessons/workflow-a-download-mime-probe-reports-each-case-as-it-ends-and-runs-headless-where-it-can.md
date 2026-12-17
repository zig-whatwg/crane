# Workflow: A download/MIME probe reports each case as it ends, and runs headless where it can

**Date**: 2026-12-16
**Lesson**: A browser probe that checks which response types a browser shows and which it downloads posts each case's result to the probe server as soon as that case ends. It runs Chrome and Firefox headless, with throwaway profiles whose download directory is inside the probe's scratch dir, and runs Safari (which has no headless mode) with `open -g -j`.

**Why**: A hidden Safari window can stall partway through a list of downloads. Once a download type is reached, the harness's timers stop firing, so a harness that reports only at the end never reports anything. Separately, a browser that downloads into the user's real ~/Downloads leaves probe files behind there.

**What Happened**: Lane text1 (GH #527) probed text/markdown, text/csv, text/calendar and other types by navigating iframes on a local server. Chrome 159 and Firefox 161 headless finished the 20 cases in seconds. Safari 27.3, launched with `open -g -j`, loaded 17 cases and then stopped at `application/yaml`, which sat in the queue after a run of downloads. Its harness reported only at the end, so the first two runs produced nothing. Once every case posted its own result, the 17 Safari answers were there to read. A second, shorter list (the types still open) completed in Safari.

**Fix**:
1. Give the harness one iframe per type with a short timeout, and have it `fetch('/result', {method: 'POST'})` the results so far after EACH case.
2. Run Chrome with `--headless=new --user-data-dir=<scratch>`, and put a `Default/Preferences` file in that directory that sets `download.default_directory` to a scratch dir.
3. Run Firefox with `--headless --no-remote --profile <scratch>`, plus a `user.js` that sets `browser.download.dir` and `browser.download.folderList=2`.
4. For Safari, snapshot `ls ~/Downloads` before the probe and compare it afterwards. Close the probe tabs by URL with AppleScript, and quit Safari if it was not running before the probe.
5. Give the served paths distinctive names (`/t/<n>/probe-<lane>-<n>`), so that any download that does land is obviously the probe's.

**Takeaway**: **Report each probe case as it ends, never only at the end.** A browser that stalls partway through still answers every case it reached.
