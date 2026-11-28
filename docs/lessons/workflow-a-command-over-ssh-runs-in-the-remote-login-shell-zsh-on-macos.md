# Workflow: a command over ssh runs in the remote login shell (zsh on macOS)

**Date**: 2026-11-28
**Lesson**: `ssh host '<command>'` hands the command line to the remote user's login shell, and on the macOS pool hosts that shell is zsh. zsh is not bash. Its NOMATCH option aborts a command whose glob matches nothing ("zsh: no matches found: .../dist/crane-*"), and under `set -e` that ends the script. A script written for bash and sent over ssh has to name its shell: `ssh host bash -c '<script>'`, with the whole script as one single-quoted word (each `'` written as `'\''`).

**Why**: A local run of the same script passes because the local shell is bash, or because the glob happens to match. Every gate that ran `crane_release build-target` directly on the Mac host never went through ssh, so nothing exercised the login shell.

**What Happened**: Lane rel2's nightly dry run for the macOS targets (12:45 PM ET 2026-11-28) built macos-arm64, copied its assets back and emptied the Mac host's dist/. The next target's script began `rm -f "$HOME/crane-release-assets/dist/"crane-*`. zsh found no match and aborted, so macos-x86_64 failed and nothing would have been published, every night.

**Fix**: tools/release/remote.zig, `bashCommand` (`bash -c` plus one `shellQuote`d word). Both of the nightly's ssh commands go through it. tests/release/remote_test.zig runs the nightly's line on an empty dist, with a path holding a quote and a space, under sh, bash and zsh. It also checks that zsh running the script directly still fails.

**Takeaway**: **A script sent over ssh runs in the remote LOGIN shell, which is zsh on macOS. Send it as `bash -c '<quoted script>'` through one tested quoting function, and test it under zsh with an empty glob and a quote-and-space argument.**
