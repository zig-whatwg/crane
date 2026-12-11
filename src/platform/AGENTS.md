# The platform

Moved verbatim from AGENTS.md (2026-11-03). The core keeps the rule as one line and points here.

## The platform boundary

**Everything platform-specific goes through the `platform` protocol** (the user, 2026-10-09):
OS services (clocks, randomness, network, files, threads), page capabilities (permissions, dialogs,
pickers, media decoding, camera, clipboard...), the storage engine, crypto primitives and layout.
It is bound at build time like the engine (`-Dplatform=darwin|linux|testing`,
`-Dplatform-module=<path>` for a third-party platform, `-Dplatform-without=<capability>` to compile
one out). The contract is [docs/platform-protocol.md](../../docs/platform-protocol.md); the migration
steps are [docs/platform-protocol-recipes.md](../../docs/platform-protocol-recipes.md); the user's
decisions are in tmp/plans/platform-decisions.md.

- No new OS access outside `src/platform/` (std.fs, std.time clock reads, std.process, curl,
  sqlite, mbedtls, BoringSSL, getenv, randomness). **Checked by `zig build lint-platform`** (part of
  `zig build test`) against `tools/platform_boundary_baseline.txt`, which only goes down.
- Old platform code stays until the migration step that replaces it retires it.

## A Reply whose caller does not wait for it lives in a PlatformReplyLink

**A Reply whose caller does not wait for it lives in a PlatformReplyLink** (GH #396, 2026-12-11).
The protocol lets a platform complete a Reply from any thread at any time, after the Browser's end
included (docs/platform-protocol.md section 4). A caller that waits for the answer (a futex, a pause
until it) may keep the context in the Browser's heap; every other caller hands the platform a
`platform_reply_link.Link` (src/html/platform_reply_link.zig): allocated from the Browser's host
allocator, its owner (the Browser-side state that takes the answer) held weakly and detached at the
owner's end (`Outstanding.detachAll`), run once. Four callers kept their context in the Browser's heap
until GH #396 (simple dialogs, geolocation, the async clipboard's read, a copy's write) - each a
use-after-free when the platform answered after the Browser's end. A new Reply-taking call names which
of the two it is, and its test completes the Reply after the Browser's end (the testing platform's
`take*Reply` hooks).
