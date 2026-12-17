# MCP for AI agents

Crane's MCP server matches `chrome-devtools-mcp`'s tools, in the browser's own process - no Node.js and no separate Chrome. Its parity with `chrome-devtools-mcp`, case by case, is published at [crane-casa.github.io/crane/mcp](https://crane-casa.github.io/crane/mcp/). The 2026-12-14 run against `chrome-devtools-mcp` 1.13.0: 107 of 121 cases equal and 14 differing only where expected, each expected difference naming the lines it hides and why - 60 of its 61 cases run a second time with `--experimentalStructuredContent`, comparing each answer's `structuredContent` too, the heap snapshot tools' `heapSnapshot*` members included; `--blockedUrlPattern` and `--allowedUrlPattern` restrict pages' and their workers' requests as Puppeteer does; `navigate_page` and `new_page` keep their timeout; 2 of its 66 tools are not implemented yet (`list_webmcp_tools`, `execute_webmcp_tool`: WebMCP, planned for 0.2).

## Over stdio: one agent

The agent starts Crane itself and talks to it over stdin and stdout, as `chrome-devtools-mcp` is used: no port is opened, no token is needed, and the browser ends with the agent's session. A client that does not search your PATH needs the binary's absolute path, written out in full - for the installer's link, `/Users/<you>/.local/bin/crane` on macOS or `/home/<you>/.local/bin/crane` on Linux (a nightly: `crane-nightly`). Every other switch goes after `--mcp` (`--slim`, `--isolated`, `--user-data-dir=<dir>`, ...).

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

### Watching what the agent does

Add `--remote-debugging-port=9222` to the arguments (`"args": ["--mcp", "--remote-debugging-port=9222"]`). MCP and CDP then share one browser, so the pages the agent opens are listed in Chrome's `chrome://inspect` (which looks at `localhost:9222` by default; `http://127.0.0.1:9222/json/list` lists them too), and Chrome's DevTools attaches to the page the agent is driving.

In stdio mode stdout carries the protocol and nothing else; the page's console output and Crane's warnings go to stderr. To keep them, start Crane through a shell that appends stderr to a file, and follow the file:

```json
{ "mcpServers": { "crane": { "command": "sh", "args": ["-c", "exec crane --mcp 2>>\"$HOME/crane-mcp.log\""] } } }
```

```bash
tail -f ~/crane-mcp.log
```

## Over HTTP: several agents, one browser

The daemon (`crane` without `--mcp`) serves MCP at `http://127.0.0.1:9223/mcp` beside CDP, so several agents - or an agent and Playwright - can share one browser. Every request carries the bearer token the daemon prints on start (`Authorization: Bearer <token>`): any program on the machine can reach a loopback port, and a web page can reach it through DNS rebinding, so the token is what keeps them from driving your browser.

In Claude Code:

```bash
claude mcp add --transport http crane http://127.0.0.1:9223/mcp --header "Authorization: Bearer <token>"
```

`--mcp-port=<n>` (0: any free port), `--mcp-tls` (TLS on loopback too), `--mcp-host=<addr>` (a non-loopback address always uses TLS) and `--mcp-cert`/`--mcp-key` configure it.

### Keeping the token across restarts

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

## Crane's own tools: page content as Markdown

`get_page_markdown` and `list_page_links` are Crane additions (chrome-devtools-mcp has no tool that returns a page's content or its links). Both are in Crane's own `content` category, on by default; `--no-category-content` turns them off.

- **`get_page_markdown`:** the selected page, or `pageId`'s, as Markdown, read from the live DOM at the moment of the call - the same Markdown `--html-dump=markdown` prints for the page and mode ([the CLI](cli.md#the-markdown)). `mode` is `content` (default: the main content, as `--html-markdown-mode=fit`) or `full` (everything a reader sees, as `raw`); `uid` (from `take_snapshot`) or `selector` scope it to one element; `maxBytes` (default 100000) cuts it with a `[truncated]` line; `includeFrames` adds the page's iframes' documents. Its result carries `structuredContent` with `url`, `title`, `bytes`, `truncated` and `mode`.
- **`list_page_links`:** every link of the page, navigation and footers included, as the same JSON lines `--html-dump=links` prints, with the page's signals and the links as `structuredContent`; it takes `includeFrames` and `maxBytes` too.

## Element input

`click`, `hover`, `drag`, `fill` and `fill_form` act on the element a snapshot uid names, through Crane's own trusted input pipeline (WebDriver's element origin): the same events, order, `isTrusted`, focus and `:hover`/`:active` as Chrome.

What Puppeteer's locator waits for, Crane waits for the same way: an element with no box (`display: none`) is acted on once it has one, a form control with a `disabled` attribute once it loses it, and a fill that cannot be made yet (a read-only field, a value the field does not take, no such option) is tried again every 100 ms; after the locator's timeout (5 s, times the CPU throttling rate) the answer is Chrome's "The element did not become interactive within the configured timeout."

Crane has no layout, so where Chrome works from geometry the results differ, as listed in the [MCP differential](https://crane-casa.github.io/crane/mcp/): `clientX`/`clientY` are 0, nothing is scrolled into view first, an overlay never takes the click (the element is the target), and an element that hit testing would pass over (`pointer-events: none`, `visibility: hidden`, `inert`) is refused with the reason, where Chrome clicks whatever lies under the element's centre. Geometry arrives with a renderer (roadmap `approx-layout`, 0.2).
