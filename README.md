<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/assets/crane-mark-dark.svg">
    <source media="(prefers-color-scheme: light)" srcset="docs/assets/crane-mark-light.svg">
    <img alt="Crane" src="docs/assets/crane-mark-light.svg" width="96">
  </picture>
</p>

<h1 align="center">Crane</h1>

<p align="center">
  A headless web platform engine written in Zig &mdash; the browser, minus the pixels.
  <br><br>
  <a href="#results">Results</a> &middot;
  <a href="#what-crane-01-ships">What 0.1 ships</a> &middot;
  <a href="#install">Install</a> &middot;
  <a href="#the-crane-cli">CLI</a> &middot;
  <a href="#embedding-crane-lib">Embedding</a> &middot;
  <a href="#building-from-source">Building with V8</a> &middot;
  <a href="#architecture">Architecture</a> &middot;
  <a href="#reporting-bugs-and-requesting-features">Reporting bugs</a>
</p>

Crane implements the web platform in Zig - DOM, the HTML parser, the CSS cascade and computed style, Fetch with HTTP/1.1 and HTTP/2, WebSockets, Service Workers, IndexedDB, Web Storage, WebCrypto, Streams, the accessibility tree and HTML's event loop - on V8 15.7 (Chrome 157's, with ICU and Temporal), with the Chrome DevTools Protocol (CDP) and a built-in Model Context Protocol (MCP) server.

> **Found a bug, or want a feature? Start in [Discussions](https://github.com/crane-casa/crane/discussions), not Issues.**
> 1. **Search** the [discussions](https://github.com/crane-casa/crane/discussions) and the [issues](https://github.com/crane-casa/crane/issues?q=is%3Aissue), open and closed. If your bug or feature is already there, add what you know to that discussion.
> 2. **If nothing matches, start a discussion:** a bug or a crash in [Bug reports](https://github.com/crane-casa/crane/discussions/categories/bug-reports), a feature in [Ideas](https://github.com/crane-casa/crane/discussions/categories/ideas).
> 3. **The Crane team reads every discussion,** opens the issue itself and links it to your discussion.
>
> Crane does not accept pull requests. A security vulnerability goes to a [private security advisory](https://github.com/crane-casa/crane/security/advisories/new) ([`SECURITY.md`](SECURITY.md)), never to a discussion.

**Crane 0.1.0 is the first release** (2026-12-15): [release notes](https://github.com/crane-casa/crane/releases/tag/v0.1.0), [changelog](CHANGELOG.md), [install](#install). Nightlies of `main` continue beside it.

> **This README describes `main`, which runs ahead of 0.1.0.** Some features below arrived after the release and are in the [nightlies](#install) only - among them the page dump (`--dump-dom`, `--html-dump=markdown|html|links`, several URLs with `--json`), the MCP tools `get_page_markdown` and `list_page_links`, and approximate geometry. For exactly what 0.1.0 does, read [the README as released](https://github.com/crane-casa/crane/blob/v0.1.0/README.md); everything since is in the [changelog's Unreleased section](CHANGELOG.md).

**No layout or pixel rendering in 0.1, by design.** Everything non-visual follows the same specifications and algorithms as Chrome, Firefox and Safari; geometry belongs to a renderer behind the platform's layout backend ([`src/platform/layout_backend.zig`](src/platform/layout_backend.zig)).

---

## Results

Measured continuously and published as static pages on GitHub Pages - the numbers live there, because they change with every run. Crane 0.1.0 was released on these:

- **[Web Platform Tests](https://crane-casa.github.io/crane/)** - Crane's 0.1 worklist ([`tests/wpt_0_1_worklist.txt`](tests/wpt_0_1_worklist.txt)) and its crashtests ([`tests/wpt_0_1_crashtests.txt`](tests/wpt_0_1_crashtests.txt)), run by the production build of the WPT runner (Crane exactly as `crane-release` builds it), per generation: passing subtests, blocking files, and every exempt file with its evidence ([`tools/wpt_gate_exemptions.txt`](tools/wpt_gate_exemptions.txt)). Generation 247, measured at the release commit (2026-12-15): **1,908,694 of 1,916,839 WPT subtests pass (99.58%)** across 15,158 WPT files - 98.9% outside `encoding/`, a mean per-file rate of 96.1% - and **0 files block the 0.1 gate**; 408 files are exempt, each with its evidence. Crane's own tests (2,545 files) are in the gate too, reported apart and never counted as WPT subtests, with 0 blocking. Beside Lightpanda's nightly of the same day, on the 18,539 test URLs both run, Crane is ahead in 148 of 155 areas.
- **[JavaScript frameworks](https://crane-casa.github.io/crane/frameworks/)** - each framework's own test suite run in Crane beside Chrome.
- **[Performance and memory](https://crane-casa.github.io/crane/performance/)** - Crane beside Chrome, Firefox, Safari, Lightpanda and Ladybird, per round. Round 19L, measured at the release commit (2026-12-15): on Linux, Crane uses 6% of Chrome's steady memory, 4% of Firefox's, 32% of Lightpanda's and 14% of Ladybird's, and 165%, 175%, 618% and 130% of their instructions (geometric means over the workloads every engine ran).
- **[MCP parity](https://crane-casa.github.io/crane/mcp/)** - Crane's MCP server against `chrome-devtools-mcp` 1.13.0, case by case. The 2026-12-14 run: 107 of 121 cases equal and 14 differing only where expected, each expected difference naming the lines it hides and why - 60 of its 61 cases run a second time with `--experimentalStructuredContent`, comparing each answer's `structuredContent` too, the heap snapshot tools' `heapSnapshot*` members included; `--blockedUrlPattern` and `--allowedUrlPattern` restrict pages' and their workers' requests as Puppeteer does; `navigate_page` and `new_page` keep their timeout; 2 of its 66 tools not implemented yet (`list_webmcp_tools`, `execute_webmcp_tool`: WebMCP, planned for 0.2).

**The 0.1 gate.** 0.1 is released when no file in the worklist blocks: a file blocks when it times out, errors or crashes, or finishes with none of its subtests passing. The only exemptions are six kinds - all three browsers intentionally differ from the spec, a test bug filed upstream, `needs-renderer`, `needs-decoder`, `follows-majority` and `single-shipper` - each listed with its evidence in [`tools/wpt_gate_exemptions.txt`](tools/wpt_gate_exemptions.txt).

---

## What Crane 0.1 ships

1. **The `crane` CLI** - a headless browser daemon that logs what the page does (navigations, `console.*`, uncaught errors and rejections) until Ctrl-C.
   - **One binary, every external library compiled in:** V8 15.7 with its ICU data, Chromium's `libc++`, libcurl with BoringSSL (Chrome 157's revision), nghttp2, zlib and Brotli, Mbed TLS (WebCrypto), libjpeg-turbo, Expat, NanoSVG and SQLite. A release binary loads only the system's C library and, on macOS, the system frameworks - `zig build check-release-linkage` holds every release build to that ([`tools/release/linkage.zig`](tools/release/linkage.zig)).
   - **CDP on** (`127.0.0.1:9222`) and **MCP on** (Streamable HTTP at `127.0.0.1:9223/mcp`, or stdio with `--mcp`) by default.
   - **ReleaseSafe, its debug information shipped apart:** the program ships without its debug information (stripped on Linux; on macOS the DWARF is only ever in the `.dSYM`), and each release and nightly publishes it as a separate asset (`crane-<tag>-<target>-symbols.tar.gz`: the `.dSYM` bundle on macOS, a `.debug` file on Linux). Unpacked beside the program, a crash prints a stack trace with source files and lines; without it, the trace names the program's build ID and each frame's offset in it. Either way it prints the build, the command line, and what to do with it - a block to paste into a discussion, or to hand to an AI agent, which searches the existing discussions and issues first. The CLI also appends each crash to a crash log on disk (see [Crash reports](#crash-reports)), so a crash is recorded even when nothing kept stderr.
2. **`crane-lib`** - Crane as a Zig package: the high-level Zig module (`crane`), and the C ABI as a static library (`libcrane.a` + [`include/crane.h`](include/crane.h), and the `crane-c` module for Zig callers).
3. **The WebDriver remote end** (`crane-webdriver`, built from source: the release archives hold `crane` and `libcrane`).

**Platforms:** macOS 13 or newer (Apple silicon and Intel) and Linux with glibc 2.31 or newer (x86_64 and arm64). Elsewhere, [build from source](#building-from-source).

**Not in 0.1** ([`docs/roadmap.toml`](docs/roadmap.toml), the 0.2 milestone): layout and pixel rendering - geometry (`getBoundingClientRect`, `elementFromPoint`, scrolling by position) and canvas pixels are 0.2; media decoders are the host's to supply (a file that needs one is exempt from the gate as `needs-decoder`); WebMCP's two MCP tools; HTTP/3.

---

## Install

```bash
curl -fsSL https://raw.githubusercontent.com/crane-casa/crane/main/install | bash
crane --version                                   # crane 0.1.0 (<commit>)
```

The one line installs the newest **release** - [github.com/crane-casa/crane/releases](https://github.com/crane-casa/crane/releases), tags `vX.Y.Z`, published as GitHub releases by the same pipeline as the nightlies ([`tools/release/main.zig`](tools/release/main.zig), [`docs/releasing.md`](docs/releasing.md)): built on Crane's own build hosts, one per target, each binary run on its target before it ships. **Nightlies** of `main` (tags `nightly-YYYY-MM-DD`, the last three kept) install with `--channel nightly`.

The two channels install side by side, as Chrome and Chrome Canary do: a release is `crane`, a nightly is `crane-nightly`. They never share a binary name, a `share/` directory or a profile directory, so a nightly on your PATH never shadows or replaces a release's `crane`.

| Asset | Runs on |
| :--- | :--- |
| `crane-<tag>-linux-x86_64.tar.gz` | Linux x86_64 with glibc 2.31 or newer (Ubuntu 20.04+, Debian 11+, RHEL 9+) |
| `crane-<tag>-linux-arm64.tar.gz` | Linux arm64 with glibc 2.31 or newer |
| `crane-<tag>-macos-arm64.tar.gz` | macOS 13 or newer, Apple silicon |
| `crane-<tag>-macos-x86_64.tar.gz` | macOS 13 or newer, Intel |

Each target also has `crane-<tag>-<target>-symbols.tar.gz` in the same release (the program's debug information: optional, see below), and a release's macOS targets their notarization log, `crane-<tag>-<target>.notary.json`. The C ABI library is a release of its own, `libcrane-<tag>` (for example `libcrane-v0.1.0`): see [Embedding Crane from C](#embedding-crane-from-c).

### The installer

On a terminal the [installer](install) opens a menu: Crane's mark, settling as it does on the website, beside a checklist of the three parts - the program (checked), the C library and the debug symbols, each with its download size - and whether to send crash reports (to the Crane developers' Sentry, with no personal data: under the row it says what a report holds and never holds; see [Crash reports](#crash-reports)). Arrows or `j`/`k` move, Space checks, Enter installs, `q` quits. It finds the newest release (or nightly), picks the assets for this machine (macOS or Linux, arm64 or x86_64; an x86_64 shell under Rosetta gets the arm64 build), names each and its size before downloading it (with curl's progress bar on a terminal), checks each against its release's `SHA256SUMS.txt` before installing any, and puts them in `~/.crane/release/<tag>/` (a nightly: `~/.crane/nightly/<tag>/`):

- the program, `bin/crane`, linked as `~/.local/bin/crane` (a nightly: `bin/crane-nightly` as `~/.local/bin/crane-nightly`; neither touches the other);
- the C library (from the `libcrane-<tag>` release): `lib/libcrane.a` (the engine's startup snapshot inside it), `include/crane.h`, `lib/crane-link.txt`, and `lib/pkgconfig/crane.pc`, which the installer writes from `crane-link.txt`; it prints the `PKG_CONFIG_PATH` line to add (`~/.crane/release/current/lib/pkgconfig`), after which `cc app.c $(pkg-config --cflags --libs crane)` builds a C program against it;
- the debug symbols, beside the program in `bin/` (`crane.dSYM` on macOS, `crane.debug` on Linux), where a crash's backtrace finds them.

When `~/.local/bin` is not on your PATH it prints the line to add; `--modify-path` adds it to your shell's startup file instead. It needs only `sh`, `curl`, `tar` and `sha256sum` or `shasum` (and `stty` for the menu); on any other OS or architecture it says what it found and points to [Building from source](#building-from-source).

Flags choose instead of the menu, for CI, Docker and plain terminals; options go after `bash -s --`:

```bash
curl -fsSL https://raw.githubusercontent.com/crane-casa/crane/main/install | bash -s -- --cli
curl -fsSL https://raw.githubusercontent.com/crane-casa/crane/main/install | bash -s -- --components=cli,lib,symbols --crash-reports=off
curl -fsSL https://raw.githubusercontent.com/crane-casa/crane/main/install | bash -s -- --version v0.1.0 --cli
curl -fsSL https://raw.githubusercontent.com/crane-casa/crane/main/install | bash -s -- --channel nightly --cli
```

`--components=cli,lib,symbols` (or `--cli`, `--lib`, `--symbols`, which combine) and `--crash-reports=on|off` skip the menu. With no option and no terminal that can draw the menu (no `/dev/tty`, `TERM` unset or `dumb`, `CI` set, or a window under 60x20) the installer installs nothing and prints these flags (exit status 2). `--channel release|nightly` chooses the channel (the release by default; until a release is published, the newest nightly), `--version <tag>` installs that release (`vX.Y.Z`) or nightly (`nightly-YYYY-MM-DD`), and `--bin-dir <dir>` links somewhere else (on a terminal the menu still opens; without one, these install the program). `--list` shows what is installed and what each holds, `--rollback` returns to the one before the current one (kept until the next install), and `--uninstall` removes a channel's installs, every part, and its link; without `--channel`, the last two act on the release when one is installed, else on the nightlies. Parts add to their install: `--lib` for the release you have installs the library beside its program. `CRANE_INSTALL_DIR` moves `~/.crane/release` (or `~/.crane/nightly`).

By hand:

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

Each archive holds `bin/crane` (a nightly: `bin/crane-nightly`) - V8's startup snapshot is inside it - `LICENSE`, `THIRD_PARTY_NOTICES.md` and `BUILD_INFO.txt` (how that asset was built and checked). Nightlies built before it was (GitHub #211) shipped the snapshot as a file beside the binary.

The debug information is optional: `tar -xzf crane-$tag-$target-symbols.tar.gz` in the same directory puts `bin/crane.dSYM` (macOS) or `bin/crane.debug` (Linux) beside the program, and a crash trace then names source files and lines. Crash reports never need it: the server resolves their addresses from the same debug information.

### Embedding Crane from C

The `libcrane-<tag>` release has `libcrane-<tag>-<target>.tar.gz` for each target. `lib/libcrane.a` is one self-contained static library - Crane, its JavaScript engine, the engine's C++ runtime and the C libraries above - so a C program links nothing else of Crane's; it keeps its debug information, so it is large. `lib/crane-link.txt` holds the system libraries and frameworks to link beside it (on Linux, glibc's `-lm -lpthread -ldl -lrt` too: a system `cc` links only what it is told), and `include/crane.h` the API. The engine's startup snapshot is inside `libcrane.a`: `crane_process_init` with no `snapshot_path` starts from it (a path overrides it, [`include/crane.h`](include/crane.h)):

```bash
tag=libcrane-v0.1.0 target=linux-x86_64
tar -xzf $tag-$target.tar.gz
cc app.c -I$tag-$target/include $tag-$target/lib/libcrane.a $(cat $tag-$target/lib/crane-link.txt) -o app
```

[`examples/c-consumer/main.c`](examples/c-consumer/main.c) loads a page and prints `ran 42`; the release pipeline links and runs it against every library asset before it publishes one, with the system's own `cc` (`linux-arm64`, which the release host has no C toolchain for, with `zig cc`).

#### macOS: signed and notarized releases

A release's macOS program is signed with a Developer ID and notarized by Apple, so Gatekeeper runs it however it was downloaded (a program outside an app bundle cannot carry a stapled ticket, so Gatekeeper checks its notarization online the first time it runs). Nightlies are not signed or notarized: macOS quarantines a file that a browser downloads, and Gatekeeper refuses to run a quarantined binary that is not notarized ("Apple could not verify ... is free of malware"). A nightly that `curl` fetches - the installer, or the steps above - or that `gh release download` fetches is not quarantined, and runs. After a browser download of a nightly, clear the quarantine from the extracted directory once, and Gatekeeper stays on for everything else:

```bash
xattr -dr com.apple.quarantine crane-nightly-2026-12-15-macos-arm64
```

---

## The `crane` CLI

```bash
crane                         # about:blank; CDP on 127.0.0.1:9222, MCP on 127.0.0.1:9223
crane https://example.com     # and open a page
```

A nightly is the same program under the name `crane-nightly`. On start it prints the CDP WebSocket URL, the MCP endpoint and its bearer token (and the TLS certificate's SHA-256 fingerprint when TLS is on), then the page's activity. Ctrl-C (SIGINT) or SIGTERM stops it cleanly. `crane --help` lists every switch: Chrome's (`--remote-debugging-port`, `--remote-debugging-pipe`, `--user-data-dir`, `--proxy-server`, `--headless`, `--no-startup-window`, ...), chrome-devtools-mcp's (`--slim`, `--categoryNetworkMocks`, `--memoryDebugging`, `--workspace`, `--isolated`, `--viewport`, ...) and Crane's (`--mcp`, `--mcp-port`, `--mcp-host`, `--mcp-tls`, `--mcp-token-file`, `--user-agent`, `--ca-bundle`, `--check-leaks`). The browser console (`zig build repl-exe`) takes the same switches through the same code ([`tools/browser_cli.zig`](tools/browser_cli.zig)).

A release and a nightly listen on the same default ports, so to run both at once give one of them others: `--remote-debugging-port=0 --mcp-port=0` takes any free ports and prints them.

### Dumping a page: HTML or Markdown

```bash
crane --dump-dom https://example.com                      # the HTML, as Chrome's headless --dump-dom
crane --html-dump=markdown https://example.com            # the page as Markdown
crane --html-dump=markdown --html-markdown-mode=fit URL   # the main content only
crane --html-dump=markdown,links --html-markdown-mode=fit URL   # content and every link, one load
crane --html-dump=markdown --json URL1 URL2 URL3          # several pages, one JSON object each
```

With `--html-dump=<formats>` (`html`, `markdown` and/or `links`, comma-separated; `--dump-dom` is `--html-dump=html`) Crane opens no listener: it loads the page, waits for its load event, prints the document in each format, in the order given, and exits. With two formats each starts with a line `<!-- crane html-dump: <format> -->`. Several URLs each load in a tab of their own, all at once, and print in the order given, each dump under a line `<!-- crane html-dump: <format> <url> -->`; a page that fails to load is named on stderr and the others still print. The browser console takes the same switches.

| When and how | |
|---|---|
| `--wait-until=load\|domcontentloaded\|networkidle` | what each page waits for before it is dumped: its load event (default, as Chrome's `--dump-dom`), its DOMContentLoaded, or its network idleness - none of its document's fetches in flight for 500 ms, so content it fetches after its load is in the dump (Puppeteer's `networkidle0`) |
| `--wait-selector=<css>` | and until an element matches, for content scripts add after load |
| `--timeout=<ms>` | give up waiting after this long (default 30000) and dump what is there; stderr names the page |
| `--json` | one JSON object per URL, a line each: `url` (after redirects), `requested_url`, `status`, `error` (null, or a name: the network error's text such as `net::ERR_CONNECTION_REFUSED`, `net::ERR_ABORTED`, `net::ERR_INVALID_URL`), `timed_out`, the page's crawl signals (`canonical`, `robots`, `x_robots_tag`, `lang`), then `html`, `markdown` and `links` (an array of the link records) as asked, `markdown_source` (with `markdown`) and `truncated` |
| `--fail-on-http-error` | exit 1 when any page's status is 400 or above; it is still dumped |

The exit status is 1 when any page failed to load.

The Markdown is built directly from the live DOM after the page's scripts have run - no HTML is serialized and converted. It walks the flat tree (shadow roots, open and closed, with their slotted content), skips what computed style hides (`display: none`, `visibility: hidden`, `content-visibility: hidden`) and the `hidden`, `inert` and `aria-hidden="true"` elements, keeps or collapses white space as computed `white-space` says, and leaves out scripts, styles, form controls and embeds. Links and images are absolute URLs with tracking parameters (`utm_*`, `fbclid`, `gclid`, ...) removed. Headings, lists (task lists from checkbox state), block quotes, fenced code (its language read from the markup: `data-lang`, `language-x`/`lang-x`/`highlight-source-x`/`brush: x` classes, a language caption), GFM tables (layout tables unwrapped), emphasis, strikethrough and MathML's TeX come out as CommonMark with GitHub's extensions.

| Switch | |
|---|---|
| `--html-dump-selector=<css>` | only the first element the selector matches (an error when none does) |
| `--html-dump-max-bytes=<n>` | cut each dump at about `n` bytes, at a line end, and add a `[truncated]` line |
| `--html-markdown-mode=raw\|fit` | `raw` (default): everything a reader sees; `fit`: also drops page chrome - `nav`, `footer`, `aside`, a `header` outside `article`/`main`, small search and login forms, dialogs, chrome landmark roles - keeping the page's first `h1` (or its title); if that would drop most of the text, the page is printed raw and stderr says so |
| `--html-markdown-links=inline\|references\|none` | `[text](url)`, numbered references listed at the end, or the text alone |
| `--html-markdown-images=keep\|alt\|none` | `![alt](src)`, the alt text, or nothing |
| `--html-markdown-front-matter` | a YAML header: `title`, `url`, `canonical`, `lang`, `description` |
| `--html-with-frames` | frames' documents too: inline in the Markdown under a heading naming their URL, and their links |
| `--html-markdown-alternate` | when the page links a Markdown version of itself (`<link rel="alternate" type="text/markdown">`), load it and print it as served instead of converting the page - if it comes back as `text/markdown` or `text/plain`; otherwise the page is converted and stderr says why. With `--json`, `markdown_source` says which (`alternate` or `converted`) |
| `--html-markdown-negotiate` | ask each page's navigation for Markdown first (`Accept: text/markdown, text/html;q=0.9, ...`, on that request and its redirects alone - the page's own requests keep the browser's) and print a `text/markdown` answer as served (`markdown_source` `negotiated`); an HTML answer is converted as usual. Off by default: a navigation is exactly a browser's |

`fit` mode also scores the blocks the landmarks did not name - link density, tag weight (`article` and `p` up, `div` and `span` down) and class or id words (nav, menu, sidebar, ads, cookie banners, newsletter, share bars, related lists, breadcrumbs, popups, Wikipedia's edit-section links and navboxes) - and drops the low ones, never the block that holds most of the page's text.

`links` prints JSON lines for crawlers, taken from the whole page whatever `fit` drops: first the page's crawl signals (`{"kind":"page","url","status","canonical","robots","x_robots_tag","lang"}` - `robots` the meta robots directives, `x_robots_tag` the response's `X-Robots-Tag` header as it came, its values comma-joined: its directives may name a crawler, `googlebot: noindex`, so the crawler parses it), then one line per link (`a`, `area`, `link` rel next/prev/canonical/alternate/sitemap, `iframe`/`frame`): its absolute `url`, its accessible name as `text`, `tag`, `rel`, `hreflang`, `type`, its `region` (the nearest `nav`, `header`, `footer`, `aside` or `main` landmark, else `other`), `same_origin`, `same_site`, and `hidden` - a link in a collapsed menu is reported, marked hidden.

### MCP for AI agents

Crane's MCP server matches `chrome-devtools-mcp`'s tools, in the browser's own process - no Node.js and no separate Chrome.

**Over stdio - the setup for one agent.** The agent starts Crane itself and talks to it over stdin and stdout, as `chrome-devtools-mcp` is used: no port is opened, no token is needed, and the browser ends with the agent's session. The examples run `crane`, the name a nightly installs as (a release: `crane`). A client that does not search your PATH needs the binary's absolute path, written out in full - for the installer's link, `/Users/<you>/.local/bin/crane` on macOS or `/home/<you>/.local/bin/crane` on Linux. Every other switch goes after `--mcp` (`--slim`, `--isolated`, `--user-data-dir=<dir>`, ...).

[Claude Code](https://code.claude.com/docs/en/mcp):

```bash
claude mcp add crane -- crane --mcp
claude mcp add --scope user crane -- /Users/<you>/.local/bin/crane --mcp    # every project, absolute path
```

[Codex](https://developers.openai.com/codex/mcp) - `codex mcp add crane -- crane --mcp`, or in `~/.codex/config.toml`:

```toml
[mcp_servers.crane]
command = "crane"        # or "/Users/<you>/.local/bin/crane"
args = ["--mcp"]
```

[Cursor](https://cursor.com/docs/context/mcp) - `.cursor/mcp.json` in a project, `~/.cursor/mcp.json` for every project; with an absolute path, `"command": "/Users/<you>/.local/bin/crane"`:

```json
{ "mcpServers": { "crane": { "command": "crane", "args": ["--mcp"] } } }
```

[VS Code](https://code.visualstudio.com/docs/agents/reference/mcp-configuration) - `.vscode/mcp.json` in a workspace, or `code --add-mcp '{"name":"crane","type":"stdio","command":"crane","args":["--mcp"]}'` for your user profile; with an absolute path, `"command": "/Users/<you>/.local/bin/crane"`:

```json
{ "servers": { "crane": { "type": "stdio", "command": "crane", "args": ["--mcp"] } } }
```

Any client that reads the common `mcpServers` JSON:

```json
{ "mcpServers": { "crane": { "command": "/Users/<you>/.local/bin/crane", "args": ["--mcp"] } } }
```

#### Watching what the agent does

Add `--remote-debugging-port=9222` to the arguments (`"args": ["--mcp", "--remote-debugging-port=9222"]`). MCP and CDP then share one browser, so the pages the agent opens are listed in Chrome's `chrome://inspect` (which looks at `localhost:9222` by default; `http://127.0.0.1:9222/json/list` lists them too), and Chrome's DevTools attaches to the page the agent is driving. In stdio mode stdout carries the protocol and nothing else; the page's console output and Crane's warnings go to stderr. To keep them, start Crane through a shell that appends stderr to a file, and follow the file:

```json
{ "mcpServers": { "crane": { "command": "sh", "args": ["-c", "exec crane --mcp 2>>\"$HOME/crane-mcp.log\""] } } }
```

```bash
tail -f ~/crane-mcp.log
```

**Over HTTP - several agents, one browser.** The daemon (`crane` without `--mcp`) serves MCP at `http://127.0.0.1:9223/mcp` beside CDP, so several agents - or an agent and Playwright - can share one browser. Every request carries the bearer token the daemon prints on start (`Authorization: Bearer <token>`): any program on the machine can reach a loopback port, and a web page can reach it through DNS rebinding, so the token is what keeps them from driving your browser. In Claude Code: `claude mcp add --transport http crane http://127.0.0.1:9223/mcp --header "Authorization: Bearer <token>"`. `--mcp-port=<n>` (0: any free port), `--mcp-tls` (TLS on loopback too), `--mcp-host=<addr>` (a non-loopback address always uses TLS) and `--mcp-cert`/`--mcp-key` configure it.

#### Keeping the token across restarts

By default each start makes a new token, which every agent then needs again. To keep one, give Crane either a file or the token itself:

- `--mcp-token-file=<path>`: the first start writes a new 256-bit token to the file, readable and writable by you only; every later start reads it from there. Crane refuses a token file that other users can read or write (`chmod 600` it) or that another user owns, and never creates the file's directory.
- `CRANE_MCP_TOKEN=<token>`: the token itself, 32 to 512 characters of `A-Z a-z 0-9 - . _ ~ + /` (then `=` padding).

Giving both is an error. The startup banner then says where the token came from (`MCP bearer token: read from <path>`, `new, written to <path>`, `from CRANE_MCP_TOKEN`) and does not print it. Over stdio there is no token, and `--mcp-token-file` with `--mcp` is an error.

```bash
crane --mcp-token-file="$HOME/.config/crane/mcp-token"
```

An agent then reads the token from the same file, or from the variable:

```bash
# Claude Code: the header is written into its configuration when you add the server
claude mcp add --transport http crane http://127.0.0.1:9223/mcp \
  --header "Authorization: Bearer $(cat "$HOME/.config/crane/mcp-token")"
```

```json
{ "mcpServers": { "crane": { "type": "http", "url": "http://127.0.0.1:9223/mcp", "headers": { "Authorization": "Bearer ${CRANE_MCP_TOKEN}" } } } }
```

(a project's `.mcp.json` for Claude Code, which expands `${CRANE_MCP_TOKEN}` from its environment), or in Codex's `~/.codex/config.toml`:

```toml
[mcp_servers.crane]
url = "http://127.0.0.1:9223/mcp"
bearer_token_env_var = "CRANE_MCP_TOKEN"
```

#### Page content as Markdown

`get_page_markdown` and `list_page_links` are Crane additions (chrome-devtools-mcp has no tool that returns a page's content or its links). `get_page_markdown`: the selected page, or `pageId`'s, as Markdown, read from the live DOM at the moment of the call - the same Markdown `--html-dump=markdown` prints for the page and mode. `mode` is `content` (default: the main content, as `--html-markdown-mode=fit`) or `full` (everything a reader sees, as `raw`); `uid` (from `take_snapshot`) or `selector` scope it to one element; `maxBytes` (default 100000) cuts it with a `[truncated]` line. Its result carries `structuredContent` with `url`, `title`, `bytes`, `truncated` and `mode`. `includeFrames` adds the page's iframes' documents. `list_page_links` returns every link of the page, navigation and footers included, as the same JSON lines `--html-dump=links` prints, with the page's signals and the links as `structuredContent`; it takes `includeFrames` and `maxBytes` too. Both are in Crane's own `content` category, on by default; `--no-category-content` turns them off.

#### Element input

`click`, `hover`, `drag`, `fill` and `fill_form` act on the element a snapshot uid names, through Crane's own trusted input pipeline (WebDriver's element origin): the same events, order, `isTrusted`, focus and `:hover`/`:active` as Chrome. What Puppeteer's locator waits for, Crane waits for the same way: an element with no box (`display: none`) is acted on once it has one, a form control with a `disabled` attribute once it loses it, and a fill that cannot be made yet (a read-only field, a value the field does not take, no such option) is tried again every 100 ms; after the locator's timeout (5 s, times the CPU throttling rate) the answer is Chrome's "The element did not become interactive within the configured timeout."

Crane has no layout, so where Chrome works from geometry the results differ, as listed in the [MCP differential](https://crane-casa.github.io/crane/mcp/): `clientX`/`clientY` are 0, nothing is scrolled into view first, an overlay never takes the click (the element is the target), and an element that hit testing would pass over (`pointer-events: none`, `visibility: hidden`, `inert`) is refused with the reason, where Chrome clicks whatever lies under the element's centre. Geometry arrives with a renderer (roadmap `approx-layout`, 0.2).

### Crash reports

When `crane` crashes it prints a banner to stderr, and it also appends a short entry to its crash log, so a crash leaves a record even when nothing kept stderr. That happens under `--mcp`, where stderr belongs to the MCP client:

| | release (`crane`) | nightly (`crane-nightly`) |
|---|---|---|
| macOS | `~/Library/Logs/Crane/crashes.log` | `~/Library/Logs/Crane Nightly/crashes.log` |
| Linux | `$XDG_STATE_HOME/crane/crashes.log` (default `~/.local/state/crane/crashes.log`) | `$XDG_STATE_HOME/crane-nightly/crashes.log` |

Each entry is one header line (the time in UTC, the process id, the binary, its version and commit, the build, OS and architecture, and the cause - a panic's message, or a signal and its address), then the stack trace, then a blank line. Only you can read the file. It keeps about the newest 512 KiB of entries: a start that finds it over 1 MiB drops the oldest ones. The stderr banner names the file (`Crash log:`). In a bug report, include the crash's entry. On macOS, Console.app also lists the file under Log Reports. `crane --smoke-crash` makes a deliberate crash, so you can see both.

The browser console (`repl`) keeps the same record in the same file: a console built for a channel appends to that channel's crash log, and its entries' header lines name `repl` where the CLI's name `crane`. `repl --smoke-crash` makes a deliberate crash of the console.

**Sending crash reports (opt-in, off by default).** Nothing leaves your machine unless you turn this on. The installer asks once, on your terminal: its menu's crash-reports row (unchecked, "not set", until you check it), or, when flags chose what to install, "Send crash reports to the Crane developers? [y/N]". Both say first that reports go to Sentry and what they hold, and `--help` names it beside `--crash-reports`. With no terminal it does not ask, and the answer is no; `--crash-reports=on|off` answers without asking. Once answered, each install names the saved choice instead of asking again. Afterwards, `crane crash-reports on`, `off`, `status` or `show` changes it, says what applies, or prints exactly what would be sent. `CRANE_CRASH_REPORTS=0` turns it off whatever the settings say. One setting covers every channel (release and nightly), in `~/Library/Application Support/Crane/settings` on macOS and `$XDG_CONFIG_HOME/crane/settings` (default `~/.config/crane/settings`) on Linux. The console honours it too.

When it is on, a crash still writes its entry to the crash log first. Then a separate, short-lived process sends one report to the Crane developers' crash service (Sentry), with a short timeout, and the crashed process does not wait for it. That process inherits only what it needs from Crane's environment: the home and settings directories, `CRANE_CRASH_REPORTS`, and the proxy variables (`https_proxy`, `http_proxy`, `all_proxy`, `no_proxy`, in either case), so a report goes out wherever Crane itself can reach. A report that could not be sent (offline, say) is sent the next time Crane starts. A report holds only:
- the binary, its version, commit, build, channel, OS and architecture;
- the kind of crash: a panic, or a signal's name and number;
- the stack frames, as offsets inside each module (the program, or a system library) plus that module's build ID and size: the names are resolved by the crash service from the debug files each release and nightly uploads, never an absolute memory address (a crash log entry from an older build sends its frames as function names with file and line numbers inside Crane's own source, or Zig's standard library);
- the message of a panic only when it is one of Zig's own safety checks (such as "integer overflow"), or the first line of one of Crane's own checks (such as "assertion failed at dom:frame_timing.zig:734:5 in queueLongAnimationFrameEntry"), never any other message;
- how Crane was started (the CLI, the console, MCP or CDP), the kind of thread that crashed (such as the browser's or the network's, never its own name), and how long Crane had run and how many tabs were open, each as a coarse range (such as "under an hour", "2-4 tabs");
- the hour it happened.

It never holds your command line, environment variables, URLs, page content, cookies or storage, memory, absolute addresses, the process id, the exact time, your machine's name, the names of the libraries on your machine, any identifier of you or your machine, or where you are: the report carries an empty location, so the crash service does not look one up from the network address it sees the report arrive from. The crash log on your disk is not filtered: only what leaves the machine is. A build made without a crash-report address (`-Dcrash-report-dsn`, given only to the published builds) never sends, and `crane crash-reports status` says so.

### Playwright and Puppeteer

Connect to a running daemon:

```js
import { chromium } from "playwright-core";
const browser = await chromium.connectOverCDP("http://127.0.0.1:9222");
```

```js
import puppeteer from "puppeteer-core";
const browser = await puppeteer.connect({ browserURL: "http://127.0.0.1:9222" });
```

Or launch Crane as the browser executable: a Chrome launcher's command line (`--remote-debugging-port`/`--remote-debugging-pipe` and Chrome's other switches, which Crane accepts and ignores) is served the way Chrome serves it. `executablePath` is the binary - the installer's link, or `bin/crane` in an extracted archive (a release: `bin/crane`):

```js
const browser = await chromium.launch({ executablePath: "/Users/<you>/.local/bin/crane" });
```

```js
const browser = await puppeteer.launch({ executablePath: "/Users/<you>/.local/bin/crane" });
```

---

## Embedding (`crane-lib`)

Crane is a Zig package. V8 is not in it - point `-Dv8-dir` at an unpacked V8 archive (see [Getting V8](#getting-v8)):

```bash
zig fetch --save git+https://github.com/crane-casa/crane#v0.1.0     # or #main for the newest
```

```zig
// build.zig
const crane = b.dependency("crane", .{
    .target = target,
    .optimize = optimize,
    .@"v8-dir" = b.option([]const u8, "v8-dir", "An unpacked V8 15.7.112.43 archive") orelse "",
});
exe.root_module.addImport("crane", crane.module("crane"));          // the Zig API
// or the C ABI: exe.root_module.addImport("crane_c", crane.module("crane-c"));
//               exe.root_module.linkLibrary(crane.artifact("crane"));
```

[`examples/zig-consumer/`](examples/zig-consumer/) is a complete consumer of both (`zig build test -Dv8-dir=<dir>` builds and runs them; each prints `ran 42`). Every nightly builds a copy of it against Crane fetched by URL and hash - what `zig fetch` gives a dependent project, which holds only `build.zig.zon`'s `.paths` - and runs it (`crane_release package-check`).

```zig
const crane = @import("crane");

var rt = try crane.initRuntime(.{}); // the snapshot built into Crane; .snapshot_path overrides it
defer rt.deinit();
var browser = try crane.Browser.create(allocator, .{});
defer browser.deinit();
try browser.navigate("data:text/html,<title>Hello</title>");
var result = try browser.eval("\"ran \" + (6 * 7)");
defer result.deinit();
```

The C ABI ([`include/crane.h`](include/crane.h)) is thread-safe: every call blocks until the Browser's thread answers, and each options struct begins with `struct_size`.

---

## Building from source

Targets: macOS (arm64, x86_64) and Linux (x86_64, arm64).

### Set up with an AI agent

Paste this prompt into a coding agent (Claude Code, Codex, Cursor, ...) running on the machine that will build Crane. It clones the repository, installs the pinned Zig and the prebuilt V8, builds the release CLI and checks it runs.

```text
Set up a local build of Crane (https://github.com/crane-casa/crane) on this machine. Follow these steps in order, run every command yourself, and stop at the first failure.

1. Detect the platform. Map it to two names:
   - macOS arm64: ZIG_TARGET=aarch64-macos, V8_TARGET=macos-arm64
   - macOS x86_64: ZIG_TARGET=x86_64-macos, V8_TARGET=macos-x86_64
   - Linux arm64: ZIG_TARGET=aarch64-linux, V8_TARGET=linux-arm64
   - Linux x86_64: ZIG_TARGET=x86_64-linux, V8_TARGET=linux-x86_64
   Any other platform is unsupported: stop and say so.

2. Check the prerequisites: git, curl, tar, xz, python3, and about 20 GB of free disk. On macOS, also the Xcode Command Line Tools (`xcode-select -p`; if missing, run `xcode-select --install` and wait for it). Ask me before installing anything that is missing.

3. Clone the repository and work inside it:
   git clone https://github.com/crane-casa/crane.git && cd crane
   Do not fetch the tests/wpt submodule; the build does not need it.

4. Install the pinned Zig, 0.17.1-dev+77c319a0f0. No other Zig works: build.zig refuses it by name.
   - From the GitHub release `toolchain-zig-0.17.1-dev.77c319a0f0` of crane-casa/crane, download `zig-$ZIG_TARGET-0.17.1-dev.77c319a0f0.tar.xz` and `SHA256SUMS`.
   - Verify the checksum (`shasum -a 256 -c --ignore-missing SHA256SUMS` on macOS, `sha256sum -c --ignore-missing SHA256SUMS` on Linux).
   - Unpack it under ~/.local/share/crane/toolchains/. Call the binary by its absolute path, `<that dir>/zig-$ZIG_TARGET-0.17.1-dev.77c319a0f0/bin/zig`, for every command below; it is ZIG from here on.
   - Check that `$ZIG version` prints exactly `0.17.1-dev+77c319a0f0`.

5. Install V8 15.7.112.43, prebuilt. A system or Homebrew V8 will not link.
   - From the GitHub release `v8-prebuilt-15.7.112.43`, download `v8-15.7.112.43-$V8_TARGET-static.tar.gz` and `SHA256SUMS`, and verify the checksum as in step 4.
   - Unpack it into jsengines/v8/ in the clone, then rename the directory to Crane's default V8 location (jsengines/v8/ is gitignored):
     mkdir -p jsengines/v8
     tar -xzf v8-15.7.112.43-$V8_TARGET-static.tar.gz -C jsengines/v8
     mv jsengines/v8/v8-15.7.112.43-$V8_TARGET-static jsengines/v8/15.7.112.43-icu
   - Verify the files inside: run `shasum -a 256 -c SHA256SUMS` (macOS) or `sha256sum -c SHA256SUMS` (Linux) in jsengines/v8/15.7.112.43-icu.
   - Delete the downloaded tarball.

6. Build the release CLI:
   set -o pipefail
   $ZIG build crane-release -j2
   - Never run a bare `zig build`, and always pass `-j2`. Every artifact compiles the whole tree at about 6 GB of memory, and a bare build compiles about nineteen of them at once.
   - The first build takes about 15 to 45 minutes. Run it in the foreground or wait for it; do not start a second build while it runs.

7. Check the result:
   ./zig-out/bin/crane --version
   ./zig-out/bin/crane --dump-dom 'data:text/html,<body><script>document.body.textContent=6*7</script>'
   The last command must print exactly `<html><head></head><body>42</body></html>`: the page loaded and its script ran.

8. Report back: the Zig path, the V8 directory, the `crane --version` line and the `<html><head></head><body>42</body></html>` line. On a failure, report the command and its first error line, and do not try fixes beyond these steps; the build rules are in AGENTS.md and docs/building-v8.md.
```

To build V8 yourself instead of using the prebuilt archive, see [Getting V8](#getting-v8).

| Requirement | |
| :--- | :--- |
| **Zig `0.17.1-dev+77c319a0f0`** | The 0.17.x branch at `77c319a0f00a`; `build.zig` refuses any other Zig by name ([`tools/zig_toolchain.zig`](tools/zig_toolchain.zig)), 0.17.0 included (ziglang/zig#37061, #37142). Builds for all four targets are on the [`toolchain-zig-0.17.1-dev.77c319a0f0`](https://github.com/crane-casa/crane/releases/tag/toolchain-zig-0.17.1-dev.77c319a0f0) pre-release. |
| **V8 15.7.112.43 with ICU** | Built against Chromium's hardened `libc++`; a system or Homebrew V8 will not link. See below. |
| **Python 3** | For the WPT server and for building V8 from source. |

> [!WARNING]
> **Never run a bare `zig build`.** Name a step and pass `-j2` (`zig build crane -j2`): a bare build compiles about nineteen artifacts at once, each analysing the whole tree at ~6 GB of memory.

### Getting V8

Crane links V8 15.7.112.43 (commit `307108153d1e`). [`docs/building-v8.md`](docs/building-v8.md) has the details: Chromium's `libc++`, ICU's data, Temporal's Rust, Chromium's Linux sysroot and the glibc floor, and the ELF `SHT_CREL` relocations Zig's linker needs stripped.

**A. Prebuilt archives** - the [`v8-prebuilt-15.7.112.43`](https://github.com/crane-casa/crane/releases/tag/v8-prebuilt-15.7.112.43) pre-release has `v8-15.7.112.43-<target>-<static|dynamic>.tar.gz` for the four targets:

```bash
tar -xzf v8-15.7.112.43-<target>-static.tar.gz -C ~/v8
(cd ~/v8/v8-15.7.112.43-<target>-static && sha256sum -c SHA256SUMS)     # macOS: shasum -a 256 -c
zig build crane-release -j2 -Dv8-dir=$HOME/v8/v8-15.7.112.43-<target>-static
```

Unpacked at `jsengines/v8/15.7.112.43-icu/`, `-Dv8-dir` can be left out.

**B. Statically, from source** (the default link, and the release builds'): a monolith - `libv8_monolith.a`, `libv8_libplatform_fat.a`, `libv8_libbase_fat.a`, `libc++_chromium.a`, `librust_v8.a` - with ICU's data linked in, so `crane` needs no `icudtl.dat` and no shared library. About 25 GB free while it builds; Xcode on macOS.

```bash
scripts/build-v8-15.7.sh all        # deps checkout build rust verify smoke install
scripts/build-v8-15.7.sh clean      # optional: ~10 GB of ninja intermediates
zig build crane-release -j2 -Dv8-link=static
```

On Linux both architectures compile against Chromium's Debian Bullseye sysroot (glibc 2.31), so a Crane linked with them for `-Dtarget=<arch>-linux-gnu.2.31` starts on every Linux with glibc 2.31 or newer.

**C. Dynamically, from source** - V8 as shared libraries (`libv8`, `libv8_libplatform`, `libv8_libbase`, Chromium's `libc++`, ICU's `libicuuc` and `libicui18n`), for faster relinks while developing. Installed beside a static install, in `out/dynamic/`:

```bash
scripts/build-v8-15.7.sh --dynamic all
zig build crane -j2 -Dv8-link=dynamic
./zig-out/bin/crane --version        # the libraries are found through the rpath the build records
```

A dynamically linked `crane` loads those libraries from the V8 directory it was built against (the build records it as the binary's rpath); move them with it, or set `DYLD_LIBRARY_PATH` (macOS) / `LD_LIBRARY_PATH` (Linux) to where they are.

### Steps

```bash
zig build crane -j2                  # the CLI at -Doptimize (zig-out/bin/crane)
zig build crane-release -j2          # the release CLI: ReleaseSafe, debug information kept (and crane.dSYM on macOS)
zig build check-release-linkage -j2  # the release CLI loads only the system's libraries (with -Dtarget=<arch>-linux-gnu.2.31: and needs no newer glibc)
zig build crane-lib-release -j2      # libcrane.a + include/crane.h
zig build crane-webdriver -j2        # the WebDriver browser (zig-out/bin/crane-webdriver)
zig build repl-exe -j2               # the browser console
zig build test -j2                   # unit and integration tests, codegen-check, every boundary lint
zig build wpt-runner -j2             # the production WPT runner (the same build as crane-release)
```

---

## Architecture

- **The web platform in Zig, step by step:** WHATWG and W3C algorithms implemented with their numbered steps as comments.
- **Generated WebIDL bindings:** the IDL of [w3c/webref](https://github.com/w3c/webref) (a pinned snapshot, [`specs/idl/`](specs/idl/)) generates `src/webidl/interfaces/`; each interface's implementation in `src/webidl/impls/` is a module reachable only through its generated interface (`zig build check-impls-boundary`).
- **A hardened allocator per Browser**, partitioned by kind (nodes, their satellite data, platform objects, bytes).
- **Two build protocols:** the [engine protocol](docs/engine-protocol.md) keeps every V8 type and call in `src/runtime/engines/v8/`, and the [platform protocol](docs/platform-protocol.md) keeps all OS access in `src/platform/`; `build.zig` names no engine, OS or platform library (`zig build lint-build`).

---

## Running the Web Platform Tests

WPT is the submodule `tests/wpt` ([crane-casa/wpt](https://github.com/crane-casa/wpt)); its upstream files are never edited, and Crane's own testharness tests are in `tests/wpt/crane/`.

```bash
git submodule update --init tests/wpt
zig build wpt -j2 -- dom/nodes/
./zig-out/bin/wpt_runner --from-file=tests/wpt_0_1_worklist.txt --wpt-root=tests/wpt --parallel=4 --output=wpt-results/my-run
```

WPT judges two builds of one tree: the **production** runner (`wpt_runner`, Crane as `crane-release` builds it), which alone gives the counts and timings, and the **bug-finding** runner (`wpt_runner_bug_finding`: a leak-checking allocator, poison-on-free, Debug checks, the C sanitizers), whose results never count and which must find no crash, leak or poisoned read. [`docs/wpt.md`](docs/wpt.md) has the rest.

---

## Reporting bugs and requesting features

Bug reports and feature requests start as [discussions](https://github.com/crane-casa/crane/discussions); the Crane team opens the issues. [`CONTRIBUTING.md`](CONTRIBUTING.md) has the whole workflow.

- **A bug or a crash?** Search the [discussions](https://github.com/crane-casa/crane/discussions) and the [issues](https://github.com/crane-casa/crane/issues?q=is%3Aissue), open and closed. If it is there, add what you know to that discussion; if not, start one in [Bug reports](https://github.com/crane-casa/crane/discussions/categories/bug-reports). A crash's banner already holds what a report needs - paste it whole, or hand it to an AI agent, whose instructions are in it. When the banner was not kept (an MCP client's stderr, for one), paste the crash's entry from the crash log instead (see [Crash reports](#crash-reports)).
- **A feature?** Search the same way, then start one in [Ideas](https://github.com/crane-casa/crane/discussions/categories/ideas): what you want Crane to do, and the page, framework or workflow that needs it.
- **Issues and pull requests:** the Crane team opens every issue from a discussion and links the two. Crane does not accept pull requests.
- **A security vulnerability?** Privately, through a [security advisory](https://github.com/crane-casa/crane/security/advisories/new) ([`SECURITY.md`](SECURITY.md)).
- **How Crane is built:** [`AGENTS.md`](AGENTS.md) is the rulebook for the people and agents working on it: spec algorithms step by step, a failing test first, no leaks, no hand-edited generated files, every lint green.
- **More:** [`docs/building-v8.md`](docs/building-v8.md) &middot; [`docs/console.md`](docs/console.md) &middot; [`docs/instances.md`](docs/instances.md) &middot; [`docs/engine-protocol.md`](docs/engine-protocol.md) &middot; [`docs/platform-protocol.md`](docs/platform-protocol.md) &middot; [`docs/roadmap.toml`](docs/roadmap.toml) &middot; [`docs/lessons/README.md`](docs/lessons/README.md) &middot; [`THIRD_PARTY_NOTICES.md`](THIRD_PARTY_NOTICES.md).

---

## License

MIT. Copyright (c) 2025 Brian Cardarella. See [`LICENSE`](LICENSE).
