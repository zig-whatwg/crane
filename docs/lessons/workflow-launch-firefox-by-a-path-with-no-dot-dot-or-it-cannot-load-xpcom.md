# Workflow: Launch Firefox by a path with no `..` in it, or it cannot load XPCOM

**Date**: 2026-12-10
**Lesson**: Firefox on macOS finds its libraries relative to the executable path it was started by. Started as `<dir>/../Firefox.app/Contents/MacOS/firefox`, it prints "Couldn't load XPCOM." and exits, so a WebDriver BiDi client sees no endpoint at all.

**Why**: The kit built the binary path from its own directory (`$kit/../Firefox.app/...`). The launcher does not canonicalize that path before resolving `XUL` and the other framework files beside the binary.

**What Happened**: Lane loadcmp1's first timed window on chat.local started Firefox 161 that way. Its start smoke failed with "no BiDi endpoint", and the window measured only Crane and Chrome. First-launch Gatekeeper slowness looked like the cause, since a manual launch from a clean path started in 1 s. The kit's own launch from the relative path still failed, and the driver log had the one line: `Couldn't load XPCOM.` The same launch from `$(cd .../MacOS && pwd -P)/firefox` loaded example.com in 150 ms. Firefox needed a second window.

**Fix**: Resolve the directory first:
```bash
ff="$(cd "$kit/../Firefox.app/Contents/MacOS" && pwd -P)/firefox"
```
Keep each run's driver log (stderr), since the one line that names the cause is there. And run the kit's own launch command in the smoke test, not a hand-typed equivalent.

**Takeaway**: **Give a browser binary an absolute, canonical path; when a driver sees "no endpoint", read the browser's stderr before blaming the host.**
