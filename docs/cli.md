# The `crane` CLI

```bash
crane                         # about:blank; CDP on 127.0.0.1:9222, MCP on 127.0.0.1:9223
crane https://example.com     # and open a page
crane --help                  # every switch
```

A nightly is the same program under the name `crane-nightly`.

## What it prints

On start it prints the CDP WebSocket URL, the MCP endpoint and its bearer token (and the TLS certificate's SHA-256 fingerprint when TLS is on), then the page's activity on stderr:

- each navigation as it starts and as its document commits (`Navigating to <url>`, `Navigated to <url> (200)`, `(same-document)` for a fragment);
- what the page prints (`[console.log] ...`);
- the exceptions and promise rejections nothing handled (`[exception] Uncaught ...`, `[rejection] Uncaught (in promise) ...`, with the script's URL and line);
- each marked with where it came from when that is not the one tab's own document (`[tab 2]`, `[frame <url>]`, `[worker <url>]`).

Ctrl-C (SIGINT) or SIGTERM stops it cleanly.

## Switches

`crane --help` lists every switch:

- **Chrome's:** `--remote-debugging-port`, `--remote-debugging-pipe`, `--user-data-dir`, `--proxy-server`, `--headless`, `--no-startup-window`, `--disable-back-forward-cache`, ...
- **chrome-devtools-mcp's:** `--slim`, `--categoryNetworkMocks`, `--memoryDebugging`, `--workspace`, `--isolated`, `--viewport`, ...
- **Crane's:** `--mcp`, `--mcp-port`, `--mcp-host`, `--mcp-tls`, `--mcp-token-file`, `--user-agent`, `--ca-bundle`, `--enable-test-utils`, `--check-leaks`.

`--disable-back-forward-cache` keeps no page in the back/forward cache, in every Browser crane makes (each CDP or MCP browser context's too): a page left is destroyed, and going back loads it again, its `notRestoredReasons` saying `masked`, as in Chrome. Without it a Browser keeps up to 8 pages its tabs left, for 600 s, and gives them back under memory pressure (all at the OS's critical level, all but 3 at its warning). A crawler or an agent that never goes back can turn it off to save that memory; Playwright launches Chrome with it.

`--enable-test-utils` exposes the [TestUtils Standard](https://testutils.spec.whatwg.org/)'s `TestUtils` namespace (`TestUtils.gc()`, a full garbage collection a page can ask for) in every window and worker of every Browser crane makes. It is off by default: the Standard keeps it out of a shipping configuration, since a page that can force a collection at will reaches collection-timing bugs from the web. Turn it on to run tests that use it, such as web-platform-tests; Crane's own WPT runs pass it, as Firefox's WPT runs set `dom.testing.testutils.enabled` and Chromium's pass `--js-flags=--expose-gc`. The WebDriver server `crane-webdriver` (`zig build crane-webdriver`) takes the same `--enable-test-utils` for the Browser of every session it makes - what a wptrunner product passes as its `webdriver_args`.

A release and a nightly listen on the same default ports, so to run both at once give one of them others: `--remote-debugging-port=0 --mcp-port=0` takes any free ports and prints them.

A Chrome launcher's command line (`--remote-debugging-port`/`--remote-debugging-pipe` and Chrome's other switches, which Crane accepts and ignores) is served the way Chrome serves it, with no MCP listener, as Chrome has none (add an MCP switch, such as `--mcp-port=9223`, for one).

## Playwright and Puppeteer

Connect to a running daemon:

```js
import { chromium } from "playwright-core";
const browser = await chromium.connectOverCDP("http://127.0.0.1:9222");
```

```js
import puppeteer from "puppeteer-core";
const browser = await puppeteer.connect({ browserURL: "http://127.0.0.1:9222" });
```

Or launch Crane as the browser executable. `executablePath` is the binary - the installer's link, or `bin/crane` in an extracted archive:

```js
const browser = await chromium.launch({ executablePath: "/Users/<you>/.local/bin/crane" });
```

```js
const browser = await puppeteer.launch({ executablePath: "/Users/<you>/.local/bin/crane" });
```

## Dumping a page: HTML or Markdown

```bash
crane --dump-dom https://example.com                      # the HTML, as Chrome's headless --dump-dom
crane --html-dump=markdown https://example.com            # the page as Markdown
crane --html-dump=markdown --html-markdown-mode=fit URL   # the main content only
crane --html-dump=markdown,links --html-markdown-mode=fit URL   # content and every link, one load
crane --html-dump=markdown --json URL1 URL2 URL3          # several pages, one JSON object each
```

With `--html-dump=<formats>` (`html`, `markdown` and/or `links`, comma-separated; `--dump-dom` is `--html-dump=html`) Crane opens no listener: it loads the page, waits for its load event, prints the document in each format, in the order given, and exits. With two formats each starts with a line `<!-- crane html-dump: <format> -->`. Several URLs each load in a tab of their own, all at once, and print in the order given, each dump under a line `<!-- crane html-dump: <format> <url> -->`; a page that fails to load is named on stderr and the others still print.

The exit status is 1 when any page failed to load.

### When and how

| Switch | |
|---|---|
| `--wait-until=load\|domcontentloaded\|networkidle` | what each page waits for before it is dumped: its load event (default, as Chrome's `--dump-dom`), its DOMContentLoaded, or its network idleness - none of its document's fetches in flight for 500 ms, so content it fetches after its load is in the dump (Puppeteer's `networkidle0`) |
| `--wait-selector=<css>` | and until an element matches, for content scripts add after load |
| `--timeout=<ms>` | give up waiting after this long (default 30000) and dump what is there; stderr names the page |
| `--json` | one JSON object per URL, a line each: `url` (after redirects), `requested_url`, `status`, `error` (null, or a name: the network error's text such as `net::ERR_CONNECTION_REFUSED`, `net::ERR_ABORTED`, `net::ERR_INVALID_URL`), `timed_out`, the page's crawl signals (`canonical`, `robots`, `x_robots_tag`, `lang`), then `html`, `markdown` and `links` (an array of the link records) as asked, `markdown_source` (with `markdown`) and `truncated` |
| `--fail-on-http-error` | exit 1 when any page's status is 400 or above; it is still dumped |

### The Markdown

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

### Links

`links` prints JSON lines for crawlers, taken from the whole page whatever `fit` drops:

1. First the page's crawl signals: `{"kind":"page","url","status","canonical","robots","x_robots_tag","lang"}` - `robots` the meta robots directives, `x_robots_tag` the response's `X-Robots-Tag` header as it came, its values comma-joined (its directives may name a crawler, `googlebot: noindex`, so the crawler parses it).
2. Then one line per link (`a`, `area`, `link` rel next/prev/canonical/alternate/sitemap, `iframe`/`frame`): its absolute `url`, its accessible name as `text`, `tag`, `rel`, `hreflang`, `type`, its `region` (the nearest `nav`, `header`, `footer`, `aside` or `main` landmark, else `other`), `same_origin`, `same_site`, and `hidden` - a link in a collapsed menu is reported, marked hidden.
