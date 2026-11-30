# Spec Compliance: Headless Chrome follows the OS appearance on macOS, not on Linux

**Date**: 2026-11-29
**Lesson**: "What headless Chrome reports" for a user preference depends on the OS it runs on, so it cannot be a Crane default by itself. Measure it on macOS, read the Linux path in Chromium's source, and make the preference host-supplied with one deterministic default.

**Why**: On macOS, `chrome --headless` is full Chrome, and its NativeTheme reads the system appearance. On Linux, the headless Ozone platform creates no `LinuxUiDelegate` (ui/ozone/platform/headless/ozone_platform_headless.cc; compare LinuxUiDelegateX11 in ozone_platform_x11.cc). `GetLinuxUi` returns null without one (ui/linux/linux_ui_factory.cc), so GTK is never loaded and `GTK_THEME` is never read.

**What Happened**: Commit 8701bfc69 went straight to main. It made the darwin adapter read `AppleInterfaceStyle` and the linux adapter read `GTK_THEME`, citing "3/3 browsers follow host OS appearance". It also loosened mcp1_emulate_test to accept whatever the host gave.
- Lane icon2's probe (tmp/plans/icon2-evidence/probe/, 2026-11-29) ran on Macs in Dark mode. Headless Chrome 158 and headless Firefox 161 both reported `prefers-color-scheme: dark`, and Chrome also reported `prefers-reduced-motion: reduce` from chat.local's setting.
- So the macOS claim was true. The Linux heuristic matched no browser.
- Crane's results would also have depended on the appearance of the pool host that ran them.

**Fix**: The preference is the embedder's. `platform.BrowserOptions.preferences` and `BrowserConfig.preferences` carry it, and the C ABI has `color_scheme`. The built-in platforms answer it (kit/browser_state `userPreferences`). The default is light, no-preference and no forced colors on every OS (main's ruling icon2-1), and CDP Emulation.setEmulatedMedia overrides it per tab. mcp1_emulate_test pins the exact `[false,false,false,false]` again.

**Takeaway**: **A browser's headless default can be the OS's. Never copy it into an adapter as an OS read: make the value host-supplied, give it one deterministic default, and measure the browser on each OS before citing it.**
