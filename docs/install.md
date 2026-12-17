# Installing Crane

```bash
curl -fsSL https://raw.githubusercontent.com/crane-casa/crane/main/install | bash
crane --version                                   # crane 0.1.0 (<commit>)
```

The one line installs the newest **release** - [github.com/crane-casa/crane/releases](https://github.com/crane-casa/crane/releases), tags `vX.Y.Z`, published as GitHub releases by the same pipeline as the nightlies ([`tools/release/main.zig`](../tools/release/main.zig), [`releasing.md`](releasing.md)): built on Crane's own build hosts, one per target, each binary run on its target before it ships. **Nightlies** of `main` (tags `nightly-YYYY-MM-DD`, the last three kept) install with `--channel nightly`.

The two channels install side by side, as Chrome and Chrome Canary do: a release is `crane`, a nightly is `crane-nightly`. They never share a binary name, a `share/` directory or a profile directory, so a nightly on your PATH never shadows or replaces a release's `crane`.

## Release assets

| Asset | Runs on |
| :--- | :--- |
| `crane-<tag>-linux-x86_64.tar.gz` | Linux x86_64 with glibc 2.31 or newer (Ubuntu 20.04+, Debian 11+, RHEL 9+) |
| `crane-<tag>-linux-arm64.tar.gz` | Linux arm64 with glibc 2.31 or newer |
| `crane-<tag>-macos-arm64.tar.gz` | macOS 13 or newer, Apple silicon |
| `crane-<tag>-macos-x86_64.tar.gz` | macOS 13 or newer, Intel |

Each target also has `crane-<tag>-<target>-symbols.tar.gz` in the same release (the program's debug information: optional, see below), and a release's macOS targets their notarization log, `crane-<tag>-<target>.notary.json`. The C ABI library is a release of its own, `libcrane-<tag>` (for example `libcrane-v0.1.0`): see [Embedding Crane from C](embedding.md#embedding-crane-from-c).

Each archive holds `bin/crane` (a nightly: `bin/crane-nightly`) - V8's startup snapshot is inside it - `LICENSE`, `THIRD_PARTY_NOTICES.md` and `BUILD_INFO.txt` (how that asset was built and checked). Nightlies built before it was (GitHub #211) shipped the snapshot as a file beside the binary.

## The installer

On a terminal the [installer](../install) opens a menu: Crane's mark, settling as it does on the website, beside a checklist of the three parts - the program (checked), the C library and the debug symbols, each with its download size - and whether to send crash reports (to the Crane developers' Sentry, with no personal data: under the row it says what a report holds and never holds; see [Crash reports](crash-reports.md)). Arrows or `j`/`k` move, Space checks, Enter installs, `q` quits. It finds the newest release (or nightly), picks the assets for this machine (macOS or Linux, arm64 or x86_64; an x86_64 shell under Rosetta gets the arm64 build), names each and its size before downloading it (with curl's progress bar on a terminal), checks each against its release's `SHA256SUMS.txt` before installing any, and puts them in `~/.crane/release/<tag>/` (a nightly: `~/.crane/nightly/<tag>/`):

- the program, `bin/crane`, linked as `~/.local/bin/crane` (a nightly: `bin/crane-nightly` as `~/.local/bin/crane-nightly`; neither touches the other);
- the C library (from the `libcrane-<tag>` release): `lib/libcrane.a` (the engine's startup snapshot inside it), `include/crane.h`, `lib/crane-link.txt`, and `lib/pkgconfig/crane.pc`, which the installer writes from `crane-link.txt`; it prints the `PKG_CONFIG_PATH` line to add (`~/.crane/release/current/lib/pkgconfig`), after which `cc app.c $(pkg-config --cflags --libs crane)` builds a C program against it;
- the debug symbols, beside the program in `bin/` (`crane.dSYM` on macOS, `crane.debug` on Linux), where a crash's backtrace finds them.

When `~/.local/bin` is not on your PATH it prints the line to add; `--modify-path` adds it to your shell's startup file instead. It needs only `sh`, `curl`, `tar` and `sha256sum` or `shasum` (and `stty` for the menu); on any other OS or architecture it says what it found and points to [building from source](building.md).

### Flags

Flags choose instead of the menu, for CI, Docker and plain terminals; options go after `bash -s --`:

```bash
curl -fsSL https://raw.githubusercontent.com/crane-casa/crane/main/install | bash -s -- --cli
curl -fsSL https://raw.githubusercontent.com/crane-casa/crane/main/install | bash -s -- --components=cli,lib,symbols --crash-reports=off
curl -fsSL https://raw.githubusercontent.com/crane-casa/crane/main/install | bash -s -- --version v0.1.0 --cli
curl -fsSL https://raw.githubusercontent.com/crane-casa/crane/main/install | bash -s -- --channel nightly --cli
```

| Flag | What it does |
| :--- | :--- |
| `--components=cli,lib,symbols` (or `--cli`, `--lib`, `--symbols`, which combine) | choose the parts and skip the menu |
| `--crash-reports=on\|off` | answer the crash-report question without asking |
| `--channel release\|nightly` | the channel (the release by default; until a release is published, the newest nightly) |
| `--version <tag>` | that release (`vX.Y.Z`) or nightly (`nightly-YYYY-MM-DD`) |
| `--bin-dir <dir>` | link somewhere else |
| `--modify-path` | add `~/.local/bin` to your shell's startup file |
| `--list` | what is installed and what each install holds |
| `--rollback` | return to the install before the current one (kept until the next install) |
| `--uninstall` | remove a channel's installs, every part, and its link |
| `CRANE_INSTALL_DIR` | moves `~/.crane/release` (or `~/.crane/nightly`) |

With no option and no terminal that can draw the menu (no `/dev/tty`, `TERM` unset or `dumb`, `CI` set, or a window under 60x20) the installer installs nothing and prints these flags (exit status 2). With `--channel`, `--version` or `--bin-dir` alone, a terminal still opens the menu; without one, they install the program. Without `--channel`, `--rollback` and `--uninstall` act on the release when one is installed, else on the nightlies. Parts add to their install: `--lib` for the release you have installs the library beside its program.

## By hand

```bash
tag=v0.1.0 target=linux-x86_64                    # or linux-arm64, macos-arm64, macos-x86_64
curl -fLO https://github.com/crane-casa/crane/releases/download/$tag/crane-$tag-$target.tar.gz
curl -fLO https://github.com/crane-casa/crane/releases/download/$tag/SHA256SUMS.txt
sha256sum -c --ignore-missing SHA256SUMS.txt      # macOS: shasum -a 256 -c --ignore-missing SHA256SUMS.txt
tar -xzf crane-$tag-$target.tar.gz
mkdir -p ~/.local/bin
ln -sf "$PWD/crane-$tag-$target/bin/crane" ~/.local/bin/crane
crane --version                                   # crane 0.1.0 (<commit>)
```

A nightly installs the same way from its tag, its program `bin/crane-nightly` linked as `crane-nightly` (`crane-nightly --version` prints its date: `crane-nightly 2026-12-15 (<commit>)`). `~/.local/bin` works on macOS too (put it on PATH in `~/.zshrc`), or link into `/opt/homebrew/bin` (Homebrew on Apple silicon) or `/usr/local/bin` (with `sudo`). The engine's startup snapshot is built into the program, so the binary starts wherever it is copied or moved; keep the extracted directory where it is only for its debug information, when you install it, which a crash trace reads from beside the binary the link points to. Nightlies built before the channel rename ship `bin/crane`: link that file as `crane-nightly` (the installer does).

The debug information is optional: `tar -xzf crane-$tag-$target-symbols.tar.gz` in the same directory puts `bin/crane.dSYM` (macOS) or `bin/crane.debug` (Linux) beside the program, and a crash trace then names source files and lines. Crash reports never need it: the server resolves their addresses from the same debug information.

## macOS: signed and notarized releases

A release's macOS program is signed with a Developer ID and notarized by Apple, so Gatekeeper runs it however it was downloaded (a program outside an app bundle cannot carry a stapled ticket, so Gatekeeper checks its notarization online the first time it runs). Nightlies are not signed or notarized: macOS quarantines a file that a browser downloads, and Gatekeeper refuses to run a quarantined binary that is not notarized ("Apple could not verify ... is free of malware"). A nightly that `curl` fetches - the installer, or the steps above - or that `gh release download` fetches is not quarantined, and runs. After a browser download of a nightly, clear the quarantine from the extracted directory once, and Gatekeeper stays on for everything else:

```bash
xattr -dr com.apple.quarantine crane-nightly-2026-12-15-macos-arm64
```
