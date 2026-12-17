# Security policy

## Reporting a vulnerability

Report a vulnerability privately, through GitHub's private vulnerability
reporting: [open a draft security advisory](https://github.com/crane-casa/crane/security/advisories/new)
on this repository. Do not open a public issue or pull request for it.

Say what is affected (a release's version and target, or a commit of
`main`), how to reproduce it - a page, a CDP or MCP message sequence, a
command line - and what an attacker gains. A crash report's block (what the
`crane` program prints when it crashes) helps; it holds no personal data.

## What to expect

- An acknowledgement within 3 working days.
- An assessment - whether we can reproduce it, how severe it is and which
  versions it affects - within 10 working days.
- A fix released as a patch release, coordinated with you: we publish the
  advisory, crediting you unless you prefer otherwise, when the fixed
  release is out.

## Supported versions

| Version | Security fixes |
| :--- | :--- |
| 0.1.x | Yes: patch releases `v0.1.N`, from the `0.1` branch |
| Nightlies (`nightly-YYYY-MM-DD`) | Fixed in the next nightly; no advisory per nightly |
| Anything older | No |

A newer minor release (0.2) ends 0.1's support; its notes will say when.

## Scope

Crane runs untrusted web content. In scope: anything a page, a network
peer or a WebSocket or HTTP/2 server can do to break the engine's isolation
(the same-origin policy, CSP, cookies and storage partitioning, the
JavaScript engine's sandboxing as Crane configures it), to read or write
outside what the specifications allow, or to crash or corrupt memory; and
the remote ends - CDP, MCP and WebDriver - accepting connections or
commands they should refuse (their origin, host and bearer-token checks).
V8 itself is Chromium's: a V8 vulnerability that is not about how Crane uses
it belongs to the [Chromium security process](https://www.chromium.org/Home/chromium-security/reporting-security-bugs/).
