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
  <a href="#install">Install</a> &middot;
  <a href="#use-it">Use it</a> &middot;
  <a href="#results">Results</a> &middot;
  <a href="#build-from-source">Build</a> &middot;
  <a href="#report-a-bug-or-request-a-feature">Report a bug</a>
</p>

Crane implements the web platform in Zig - DOM, the HTML parser, the CSS cascade and computed style, Fetch with HTTP/1.1 and HTTP/2, WebSockets, Service Workers, IndexedDB, Web Storage, WebCrypto, Streams, the accessibility tree and HTML's event loop - on V8 15.7 (Chrome 157's, with ICU and Temporal), with the Chrome DevTools Protocol (CDP) and a built-in Model Context Protocol (MCP) server.

> **Found a bug, or want a feature? Start in [Discussions](https://github.com/crane-casa/crane/discussions), not Issues.**
> 1. **Search** the [discussions](https://github.com/crane-casa/crane/discussions) and the [issues](https://github.com/crane-casa/crane/issues?q=is%3Aissue), open and closed. If it is already there, add what you know to that discussion.
> 2. **If nothing matches, start a discussion:** a bug or a crash in [Bugs](https://github.com/crane-casa/crane/discussions/categories/bugs), a feature in [Ideas](https://github.com/crane-casa/crane/discussions/categories/ideas).
> 3. **The Crane team reads every discussion,** opens the issue itself and links it to your discussion.
>
> Crane does not accept pull requests. A security vulnerability goes to a [private security advisory](https://github.com/crane-casa/crane/security/advisories/new) ([`SECURITY.md`](SECURITY.md)), never to a discussion.

**Status:** [Crane 0.1.0](https://github.com/crane-casa/crane/releases/tag/v0.1.0) is the first release (2026-12-15). This README describes `main`, which runs ahead of it: the page dump (`--dump-dom`, `--html-dump`), the MCP tools `get_page_markdown` and `list_page_links`, and approximate geometry are in the nightlies only. What 0.1.0 does is in [the README as released](https://github.com/crane-casa/crane/blob/v0.1.0/README.md); everything since is in the [changelog](CHANGELOG.md).

**No layout or pixel rendering in 0.1, by design.** Everything non-visual follows the same specifications and algorithms as Chrome, Firefox and Safari; geometry belongs to a renderer behind the platform protocol's layout capability ([`docs/platform-protocol.md`](docs/platform-protocol.md), 6.9); `main` ships an approximate one ([`src/platform/kit/html_layout/`](src/platform/kit/html_layout/)).

---

## Install

```bash
curl -fsSL https://raw.githubusercontent.com/crane-casa/crane/main/install | bash
crane --version                                   # crane 0.1.0 (<commit>)
```

- **Runs on:** macOS 13 or newer (Apple silicon and Intel) and Linux with glibc 2.31 or newer (x86_64 and arm64). Elsewhere, [build from source](#build-from-source).
- **Nightlies** of `main` install with `--channel nightly`, as `crane-nightly`, beside the release and never in its place.
- **On a terminal** the installer opens a menu: the program, the C library, the debug symbols, and whether to send crash reports (off unless you turn them on). In CI, flags choose instead: `bash -s -- --cli`.
- **Every option, the release assets and installing by hand:** [`docs/install.md`](docs/install.md).

---

## Use it

**A headless browser for your tools.** It logs the page's navigations, console output and uncaught errors until Ctrl-C, with CDP on `127.0.0.1:9222` and MCP on `127.0.0.1:9223/mcp`:

```bash
crane https://example.com
```

**An MCP server for AI agents** - `chrome-devtools-mcp`'s tools, in the browser's own process, with no Node.js and no separate Chrome:

```bash
claude mcp add crane -- crane --mcp
```

Codex, Cursor, VS Code, sharing one browser over HTTP, and keeping the bearer token: [`docs/mcp.md`](docs/mcp.md).

**Playwright and Puppeteer** connect over CDP, or launch Crane as the browser:

```js
const browser = await chromium.connectOverCDP("http://127.0.0.1:9222");
const browser = await puppeteer.launch({ executablePath: "/Users/<you>/.local/bin/crane" });
```

**A page as HTML, Markdown or links** - loads, waits, prints, exits:

```bash
crane --dump-dom https://example.com                            # the HTML, as Chrome's headless --dump-dom
crane --html-dump=markdown --html-markdown-mode=fit URL         # the main content as Markdown
crane --html-dump=markdown,links --json URL1 URL2               # several pages, one JSON object each
```

Every switch, the Markdown rules and the link records: [`docs/cli.md`](docs/cli.md).

**Inside your program** - as a Zig package (`crane-lib`) or a C library (`libcrane.a` + [`include/crane.h`](include/crane.h)): [`docs/embedding.md`](docs/embedding.md).

**When it crashes,** it prints a banner to paste into a bug report and appends an entry to a crash log on disk. Crash reports to the Crane developers are opt-in and off by default; a report never holds your URLs, page content, command line or anything that identifies you. What a report holds, and the log's location: [`docs/crash-reports.md`](docs/crash-reports.md).

---

## Results

Measured continuously and published at [crane-casa.github.io/crane](https://crane-casa.github.io/crane/). Crane 0.1.0 was released on these, measured at the release commit (2026-12-15):

| | |
|---|---|
| **[Web Platform Tests](https://crane-casa.github.io/crane/)** | **1,908,694 of 1,916,839 WPT subtests pass (99.58%)** across 15,158 WPT files (98.9% outside `encoding/`; 96.1% mean per file), and **0 files block the 0.1 gate**. Against Lightpanda's nightly of the same day, on the 18,539 test URLs both run, Crane is ahead in 148 of 155 areas. |
| **[Performance and memory](https://crane-casa.github.io/crane/performance/)** | On Linux, Crane uses 6% of Chrome's steady memory, 4% of Firefox's, 32% of Lightpanda's and 14% of Ladybird's, and 165%, 175%, 618% and 130% of their instructions (geometric means, round 19L). |
| **[MCP parity](https://crane-casa.github.io/crane/mcp/)** | Against `chrome-devtools-mcp` 1.13.0: 107 of 121 cases equal, 14 differing only where expected; 64 of its 66 tools (WebMCP's two are planned for 0.5). |
| **[JavaScript frameworks](https://crane-casa.github.io/crane/frameworks/)** | Each framework's own test suite, run in Crane beside Chrome. |

**The 0.1 gate:** no file in the worklist ([`tests/wpt_0_1_worklist.txt`](tests/wpt_0_1_worklist.txt), with its crashtests) times out, errors, crashes, or passes none of its subtests, run by the production WPT runner (Crane exactly as `crane-release` builds it). 408 files are exempt, each under one of six kinds - all three browsers intentionally differ from the spec, a test bug filed upstream, `needs-renderer`, `needs-decoder`, `follows-majority`, `single-shipper` - with its evidence in [`tools/wpt_gate_exemptions.txt`](tools/wpt_gate_exemptions.txt). Crane's own tests (2,545 files) are in the gate too, reported apart and never counted as WPT subtests, with 0 blocking.

---

## What 0.1 ships

1. **The `crane` CLI:** CDP and MCP on by default. One binary with every external library compiled in - V8 with its ICU data, Chromium's `libc++`, libcurl with BoringSSL, nghttp2, zlib, Brotli, Mbed TLS, libjpeg-turbo, Expat, NanoSVG and SQLite - loading only the system's C library and, on macOS, the system frameworks (`zig build check-release-linkage`). ReleaseSafe; its debug information ships as a separate asset, for crash traces with file and line.
2. **`crane-lib`:** the Zig module (`crane`) and the C ABI as a static library (`libcrane.a` + [`include/crane.h`](include/crane.h); the `crane-c` module for Zig callers).
3. **The WebDriver remote end** (`crane-webdriver`, built from source).

**Not in 0.1** ([`docs/roadmap.toml`](docs/roadmap.toml), the 0.2 milestone): layout and pixel rendering - geometry (`getBoundingClientRect`, `elementFromPoint`, scrolling by position) and canvas pixels; media decoders, which are the host's to supply (a file that needs one is exempt as `needs-decoder`). Planned for 0.5: WebMCP and its two MCP tools, HTTP/3 and WebTransport, WebRTC, WebGL, WebGPU and the Web Speech API.

---

## Build from source

```bash
zig build crane-release -j2          # the release CLI (zig-out/bin/crane)
```

> [!WARNING]
> **Never run a bare `zig build`.** Name a step and pass `-j2`: a bare build compiles about nineteen artifacts at once, each at ~6 GB of memory.

- **Needs:** Zig `0.17.1-dev+77c319a0f0` exactly (`build.zig` refuses any other), V8 15.7.112.43 with ICU (prebuilt archives on the [`v8-prebuilt-15.7.112.43`](https://github.com/crane-casa/crane/releases/tag/v8-prebuilt-15.7.112.43) release; a system V8 will not link) and Python 3.
- **Easiest:** paste the setup prompt in [`docs/building.md`](docs/building.md) into a coding agent; it installs both and builds Crane.
- **Everything else** - building V8 statically or dynamically, every build step, running the Web Platform Tests: [`docs/building.md`](docs/building.md), [`docs/building-v8.md`](docs/building-v8.md), [`docs/wpt.md`](docs/wpt.md).

---

## Architecture

- **The web platform in Zig, step by step:** WHATWG and W3C algorithms implemented with their numbered steps as comments.
- **Generated WebIDL bindings:** the IDL of [w3c/webref](https://github.com/w3c/webref) (a pinned snapshot, [`specs/idl/`](specs/idl/)) generates `src/webidl/interfaces/`; each interface's implementation in `src/webidl/impls/` is a module reachable only through its generated interface (`zig build check-impls-boundary`).
- **A hardened allocator per Browser**, partitioned by kind (nodes, their satellite data, platform objects, bytes).
- **Two build protocols:** the [engine protocol](docs/engine-protocol.md) keeps every V8 type and call in `src/runtime/engines/v8/`, and the [platform protocol](docs/platform-protocol.md) keeps all OS access in `src/platform/`; `build.zig` names no engine, OS or platform library (`zig build lint-build`).

More: [`docs/instances.md`](docs/instances.md) &middot; [`docs/roadmap.toml`](docs/roadmap.toml) &middot; [`docs/lessons/README.md`](docs/lessons/README.md) &middot; [`AGENTS.md`](AGENTS.md), the rulebook for the people and agents who work on Crane.

---

## Report a bug or request a feature

Start in [Discussions](https://github.com/crane-casa/crane/discussions), as the note at the top says; [`CONTRIBUTING.md`](CONTRIBUTING.md) has the whole workflow. For a crash, paste its banner whole, or the crash's entry from the [crash log](docs/crash-reports.md#the-crash-log) when the banner was not kept.

---

## License

MIT. Copyright (c) 2025 Brian Cardarella. See [`LICENSE`](LICENSE). Third-party code: [`THIRD_PARTY_NOTICES.md`](THIRD_PARTY_NOTICES.md).
