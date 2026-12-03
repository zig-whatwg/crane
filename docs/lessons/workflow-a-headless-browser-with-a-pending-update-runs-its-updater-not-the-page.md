# Workflow: A headless browser with a pending update runs its updater, not the page

**Date**: 2026-12-03
**Lesson**: A Firefox probe that never posts a result may be Firefox applying a staged update at every launch; run a copy of the app from a scratch path, whose update directory has nothing staged.

**Why**: Firefox keeps its staged update under a directory keyed on the install path (~/Library/Caches/Mozilla/updates/Applications/Firefox/updates/0, `update.status` "applied"). Every launch of that install, headless included, starts `updater.app` first. While the update cannot be swapped in, each launch repeats it and the page never loads. A throwaway profile with `app.update.*` preferences does not help, because the update is already staged for the install, not for the profile.

**What Happened**: Lane stateser1 probed Chrome, Firefox and Safari on User Timing detail serialization and cross-document navigation API state (tmp/probes/stateser1). Chrome and Safari posted their results at once. Firefox 161 headless posted nothing in two runs of 120 s per page: `pgrep` showed `org.mozilla.updater ... /Applications/Firefox.app ... replace` beside each firefox process, and `update.status` still read "applied" afterwards. Firefox Nightly on the Mac was 149.0a1 and chat2's Firefox was 126, both too old to stand for the shipping browser.

**Fix**: copy the app and run the copy, then delete it:

```bash
cp -R /Applications/Firefox.app tmp/<lane>/ff/        # ~530 MB
tmp/<lane>/ff/Firefox.app/Contents/MacOS/firefox --headless --no-remote --profile <throwaway> <url>
rm -rf tmp/<lane>/ff
```

The copy's install path has no staged update, so it starts the page at once (all three pages posted in seconds). Never kill the user's updater, and never change the user's own Firefox install.

**Takeaway**: **When a headless Firefox probe stays silent, look for `org.mozilla.updater` before blaming the page: a staged update replays at every launch of that install, and a copy of the app at a scratch path runs it cleanly.**
