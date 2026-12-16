# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).
A release's version is build.zig.zon's `.version`, the one place it is written
([docs/releasing.md](docs/releasing.md)).

## [Unreleased]

### Added

- **`crane_version()`** in `include/crane.h`: libcrane's version,
  build.zig.zon's `.version`, as a static string (#492).

### Changed

- **The project's old name is gone from Crane's public names** (#519).
  `include/whatwg.h`, `whatwg_backend.h` and `whatwg_types.h` (the platform
  backend's C API) are `include/crane_platform.h`,
  `crane_platform_backend.h` and `crane_platform_types.h`, and every
  `whatwg_` / `WHATWG_` name in them is `crane_` / `CRANE_`
  (`whatwg_platform_t` is `crane_platform_t`, `whatwg_*_vtable_t`
  `crane_*_vtable_t`, `WHATWG_CAP_*` `CRANE_CAP_*`); `include/module.modulemap`'s
  module `CWhatWG` is `CCrane`. The headers can be included together with
  `crane.h`.
- libwhatwg (static and shared, the `lib` build step) is libcrane_platform:
  its 41 exported `whatwg_platform_*` functions are `crane_platform_*`, and
  its 31 exported `WHATWG_CAP_*` constants `CRANE_CAP_*` (#519).
- The build's public Zig module `whatwg` (`src/root.zig`, every module) is
  `crane-specs` (#519).
- The Swift binding's package and module `WhatWG` are `Crane`,
  `CWhatWG.xcframework` is `CCrane.xcframework` and its `WhatWG*` types are
  `Crane*`; the Kotlin binding is `bindings/kotlin/crane`, package
  `com.crane`, with `Crane*` types and the JNI library `crane-jni` (#519).

### Removed

- From libcrane (`libcrane.a`, shipped by 0.1.0, whose header `crane.h`
  declared none of them; #519): `whatwg_runtime_init` and
  `whatwg_runtime_shutdown` (use `crane_process_init` and
  `crane_process_shutdown`), `whatwg_browser_create`, `_destroy`,
  `_navigate` and `_evaluate` (use `crane_browser_create`,
  `crane_browser_destroy`, `crane_tab_create`, `crane_tab_navigate` and
  `crane_tab_evaluate`), `whatwg_interface_count` (it returned a fixed 800),
  and its copies of the platform backend's 41 `whatwg_platform_*` functions
  and 31 `WHATWG_CAP_*` constants, which are libcrane_platform's
  (`crane_platform_*`, `CRANE_CAP_*`).
- `include/whatwg.h`'s `whatwg_context_create`, `_destroy`, `_evaluate`,
  `_run_event_loop` and `_step_event_loop` and `whatwg_free`, which no
  library ever exported: `crane.h`'s Browsers and tabs do that work, each
  Browser running its own event loop on a thread of its own - with the Swift
  and Kotlin bindings' `runEventLoop()` and `stepEventLoop()` (#519).
- libwhatwg_full and the `lib-full` build step (the same library as
  libcrane, the `crane-lib` step), and the stub `whatwg` executable with the
  `run` step (#519).
- libcrane's `whatwg_version()` export, which no header declared: it is
  `crane_version()` now (#492).
- `whatwg_version_string()` from `include/whatwg.h`, which no library ever
  exported, with the Swift binding's `WhatWGPlatform.version` (it returned a
  fixed "0.1.0-dev") and the Kotlin binding's `WhatWGPlatform.version`, which
  called it; their ABI version (`abiVersion`) stays (#492).

### Fixed

- `THIRD_PARTY_NOTICES.md` names two components V8's archives compile in that
  0.1.0's notices missed - LLVM libc's math functions (Apache-2.0 with LLVM
  Exceptions, and its legacy University of Illinois/NCSA license) and the
  port of CPython's list sort behind `Array.prototype.sort` (the PSF License)
  - with their full license texts; the notices are now held to a license
  manifest the V8 build writes (#493).

## [0.1.0] - 2026-12-15

Crane's first release: a headless web platform engine in Zig - the browser,
minus the pixels. Published as GitHub releases `v0.1.0` (the `crane` program
and its debug symbols, for linux-x86_64, linux-arm64, macos-arm64 and
macos-x86_64) and `libcrane-v0.1.0` (the C library), installed by the one-line
installer.

### Added

- **The engine.** DOM, the HTML parser, the CSS cascade, selectors and
  computed style, Fetch over HTTP/1.1 and HTTP/2 (libcurl with BoringSSL at
  Chrome 157's revision, nghttp2), WebSockets, XMLHttpRequest, EventSource,
  Service Workers, IndexedDB, Web Storage, the Cookie Store API, WebCrypto,
  Streams, Compression, Encoding, URL and URLPattern, Content Security
  Policy, Trusted Types, the accessibility tree and HTML's event loop, on V8
  15.7 (Chrome 157's, with ICU and Temporal). Everything follows the
  specifications and, where they differ, the browsers (AGENTS.md, golden
  rule 2).
- **The `crane` CLI**: a headless browser daemon with the Chrome DevTools
  Protocol on `127.0.0.1:9222` and a built-in Model Context Protocol server
  on `127.0.0.1:9223/mcp` (or stdio with `--mcp`), Chrome's and
  chrome-devtools-mcp's switches, an opt-in crash reporter and a crash log.
  `crane --version` prints `crane 0.1.0 (<commit>)`.
- **CDP** for Playwright, Puppeteer and Chrome DevTools: Crane answers
  `Browser.getVersion` as `Crane/0.1.0`, with its own user agent (Chrome
  157's reduced user agent plus `Crane/0.1`).
- **MCP**: the chrome-devtools-mcp 1.13.0 tool set, built in; the
  2026-12-14 differential has 107 of 121 cases equal and 14 differing only
  where expected ([MCP parity](https://zig-whatwg.github.io/crane/mcp/)).
- **WebDriver**: the W3C WebDriver remote end (`crane-webdriver`, built
  from source).
- **`crane-lib`**: Crane as a Zig package (the `crane` module) and as a C
  library (`libcrane.a`, `include/crane.h`), each with the engine's startup
  snapshot built in.
- **Releases**: signed and notarized macOS programs; debug information
  shipped apart (`-symbols` assets, uploaded to the crash service); the
  installer's release channel, beside the nightlies (`--channel nightly`).
- **Results at release**, measured at the release commit: Web Platform Tests
  generation 247 - 1,908,694 of
  1,916,839 WPT subtests passing (99.58%) across
  15,158 WPT files, 0 files blocking the 0.1
  gate (408 exempt, each with its evidence), and Crane's own
  tests (2,545 files) with 0 blocking
  ([WPT results](https://zig-whatwg.github.io/crane/)); performance
  round 19L: on Linux, Crane uses 6% of Chrome's steady memory, 4% of Firefox's, 32% of Lightpanda's and 14% of Ladybird's, and 165%, 175%, 618% and 130% of their instructions (geometric means over the workloads every engine ran)
  ([performance](https://zig-whatwg.github.io/crane/performance/)).

### Known limitations

- **No layout or pixel rendering.** Crane computes style but not geometry:
  `getBoundingClientRect`, `elementFromPoint`, scroll positions and the like
  answer as a document with no layout does, and a canvas draws no pixels.
  Both are 0.2.
- **Media decoders are the host's.** Crane decodes no audio or video of its
  own: a host supplies the decoders (a file that needs one is exempt from
  the gate as `needs-decoder`).
- **The 0.1 gate's exemptions.** A worklist file may be exempt from the gate
  only as one of six kinds, each listed with its evidence in
  [`tools/wpt_gate_exemptions.txt`](tools/wpt_gate_exemptions.txt): all three
  browsers intentionally differ from the specification, a test bug filed
  upstream, `needs-renderer`, `needs-decoder`, `follows-majority` and
  `single-shipper`.
- **MCP**: WebMCP's two tools (`list_webmcp_tools`, `execute_webmcp_tool`)
  are not implemented.
- **Platforms**: macOS 13+ and Linux with glibc 2.31+, on arm64 and x86_64.
  No Windows or iOS builds are published.
- **Nightlies** are not signed or notarized on macOS.

### What's next

[Milestone 0.2](https://github.com/zig-whatwg/crane/milestones) and
[`docs/roadmap.toml`](docs/roadmap.toml): layout and canvas pixels, HTTP/3,
WebMCP, and the rest of what 0.1 left out. Patch releases `0.1.N` come from
the `0.1` branch ([docs/releasing.md](docs/releasing.md)); security fixes are
described in [SECURITY.md](SECURITY.md).

### Development history

These notes were written as each part landed on `main` before the release.
The versions they name (`v0.2.0` to `v0.8.0`) were development milestones,
never released, and their "Known Issues" describe the tree as it was then;
all of it is part of 0.1.0.

#### Added - WPT Regression Gating (`tests/wpt_runner/baseline.zig`)

A recorded expectation per WPT test file, and a comparison that fails when a
result gets worse. Previously a run reported pass and fail counts but nothing
consumed them, and the CI job discarded its exit code three separate ways, so
no WPT result could turn a build red.

- **`--baseline=path`** - Compare the finished run against
  `tests/wpt_expectations.jsonl`. Exits nonzero if anything regressed.
- **`--update-baseline`** - Record this run's results instead of comparing.
  Merges into the existing file, so recording one category leaves the rest
  alone.

A regression is a status that got worse, a drop in passing subtests, or a
baselined file that did not run. Improvements and newly discovered files are
reported but do not fail.

Comparison is scoped to the paths the run actually selected, so a job covering
one category is not told that every other category went missing. Recording
reaches the same end by merging, so it does not delete them either.

#### Fixed - WPT server port sweep (`build.zig`)

The pre-run sweep did not cover port 9000, where `wpt serve` binds its HTTP/2
listener. Because `wpt serve` treats any single bind failure as fatal and tears
down all its other listeners, one orphaned subprocess left nothing serving on
8000 and every test timed out.

#### Added - CookieStore API Implementation (v0.8.0 - 2025-12-05)

##### WHATWG Cookie Store API (`src/cookiestore/`)
Complete implementation of the [WHATWG Cookie Store API](https://cookiestore.spec.whatwg.org/) in native Zig.

- **Core Types** (`src/cookiestore/cookie.zig`)
  - `Cookie` struct with all RFC 6265bis fields (name, value, domain, path, expiry, etc.)
  - `SameSite` enum (strict, lax, none)
  - `PartitionKey` for CHIPS (Cookies Having Independent Partitioned State)
  - `CookieListItem` for WebIDL conversion

- **Cookie Jar** (`src/cookiestore/jar.zig`)
  - Efficient cookie collection management
  - Store/retrieve with automatic deduplication
  - Domain and path matching per RFC 6265bis
  - Cookie sorting (longer paths first, earlier creation first)
  - Automatic expiration cleanup
  - Configurable limits (50 per domain, 3000 total)

- **Algorithms** (`src/cookiestore/algorithms.zig`)
  - `queryCookies` - Retrieve cookies matching criteria (HttpOnly filtered for JS API)
  - `setCookie` - Create and store cookies with full validation
  - `deleteCookie` - Remove cookies via expiration

- **Validation** (`src/cookiestore/validation.zig`)
  - RFC 6265bis name/value character validation
  - Size limits (4096 bytes name+value)
  - Cookie prefix validation (__Host-, __Secure-)
  - Reserved prefix rejection

- **Domain/Path Matching** (`src/cookiestore/domain_matching.zig`)
  - Domain matching per RFC 6265bis 5.1.3
  - Path matching per RFC 6265bis 5.1.4
  - Public suffix validation using existing PSL
  - Registrable domain suffix checks

- **HTTP Integration** (`src/cookiestore/http_integration.zig`)
  - `generateCookieHeader` - Build Cookie header for requests
  - `parseSetCookieHeader` - Parse Set-Cookie headers from responses
  - Cookie attribute parsing (Expires, Max-Age, Domain, Path, SameSite, etc.)

- **Change Observer** (`src/cookiestore/change_observer.zig`)
  - Track cookie changes (set, delete)
  - Listener registration for change notifications
  - Observable changes filtering (domain/path/name)

- **Storage Integration** (`src/cookiestore/storage.zig`)
  - Persistent cookie storage via Storage Standard
  - JSON serialization/deserialization
  - Backend-agnostic (memory, SQLite, LevelDB)

##### WebIDL Interfaces (`src/webidl/impls/`)
- **CookieStore** - JavaScript API for cookie operations
  - `get(name)` / `get(options)` - Retrieve single cookie
  - `getAll()` / `getAll(name)` / `getAll(options)` - Retrieve all matching cookies
  - `set(name, value)` / `set(options)` - Store a cookie
  - `delete(name)` / `delete(options)` - Remove a cookie
  - `onchange` event handler

- **CookieStoreManager** - Service Worker subscription management
  - `subscribe(subscriptions)` - Subscribe to cookie changes
  - `getSubscriptions()` - Get current subscriptions
  - `unsubscribe(subscriptions)` - Remove subscriptions

- **CookieChangeEvent** - Change notification events
  - `changed` - FrozenArray of added/modified cookies
  - `deleted` - FrozenArray of removed cookies

- **ExtendableCookieChangeEvent** - Service Worker variant
  - Extends ExtendableEvent for SW lifecycle

##### Window/ServiceWorker Integration
- `Window.cookieStore` attribute
- `ServiceWorkerGlobalScope.cookieStore` attribute
- `ServiceWorkerGlobalScope.oncookiechange` handler
- `ServiceWorkerRegistration.cookies` attribute

##### Security Features
- SecureContext enforcement (HTTPS only)
- HttpOnly cookies never exposed via JavaScript API
- SameSite attribute enforcement
- Partitioned cookie isolation (CHIPS)
- Public suffix list validation
- Cookie prefix validation

##### Test Coverage
- 74 core module tests (cookie, jar, algorithms, validation, domain matching, HTTP integration)
- 17 WebIDL integration tests
- Zero memory leaks verified
- WPT test runner configured (55 test files)

#### Breaking Changes - Cookie Implementation Migration

##### Removed: `src/fetch/cookies/` module
The standalone cookie implementation has been removed in favor of the unified
`CurlCookieManager` that integrates with libcurl.

**Before (deprecated):**
```zig
const cookies = @import("fetch").cookies;
const store = cookies.CookieStore.init(allocator);
defer store.deinit();
try store.setCookie("session=abc123", "example.com", "/", true);
```

**After:**
```zig
const fetch = @import("fetch");
const CurlCookieManager = fetch.CurlCookieManager;
const CookieStore = fetch.CookieStore;

// Option 1: Direct CurlCookieManager access
const manager = try CurlCookieManager.init(allocator, null);
defer manager.deinit();
try manager.set(.{ .name = "session", .value = "abc123", .domain = ".example.com", ... });

// Option 2: CookieStore API (recommended for WebIDL compatibility)
const store = try CookieStore.init(allocator, manager, null);
defer store.deinit();
try store.setNameValue("session", "abc123");
```

**Benefits of new implementation:**
- Cookies automatically shared with Fetch API requests
- Cookies automatically shared with WebSocket handshakes
- Proper domain/path matching via libcurl
- Optional disk persistence
- Thread-safe operations
- CookieChangeEvent support for change detection

**Migration notes:**
- `fetch.cookies.CookieStore` is replaced by `fetch.network.cookie_store.CookieStore`
- `fetch.cookies.Cookie` is replaced by `fetch.network.curl_cookies.Cookie`
- Manual cookie header building (`buildCookieHeader`) is no longer needed - libcurl handles it
- Cookie extraction from responses is automatic when using `LibcurlBackend`
- The `HttpFetchOptions.cookie_store` field is replaced by `HttpFetchOptions.cookie_manager`

#### Added - Fetch API Implementation (v0.7.0 - 2025-11-27)

##### Core Fetch Infrastructure (`src/fetch/`)
- **Headers** - WHATWG-compliant header list implementation
  - Case-insensitive header name handling
  - append/delete/get/has/set operations
  - Header validation and guard modes (none, immutable, request, request-no-cors, response)
  - Iterator support via entries/keys/values

- **Request** - HTTP request representation
  - Full request initialization from URL string or RequestInfo
  - Supported modes: cors, navigate, no-cors, same-origin
  - Credentials modes: include, omit, same-origin
  - Redirect modes: error, follow, manual
  - Cache modes: default, force-cache, no-cache, no-store, only-if-cached, reload
  - Body handling and cloning support

- **Response** - HTTP response representation
  - Status code and status text
  - Response types: basic, cors, default, error, opaque, opaqueredirect
  - Static constructors: error(), redirect(), json()
  - Body reading with clone support
  - ok property (200-299 status range)

- **Body Mixin** - Shared body handling
  - arrayBuffer(), blob(), formData(), json(), text() methods
  - Body used/disturbed tracking
  - Stream-based body consumption

##### Fetch Algorithms (`src/fetch/algorithms/`)
- **Main Fetch** - Top-level fetch algorithm
  - Request validation and preprocessing
  - Recursive fetch with redirect handling
  - Response filtering and CORS checks

- **Scheme Fetch** - URL scheme-specific handlers
  - about: scheme (about:blank support)
  - data: URL processing with MIME type extraction
  - blob: scheme placeholder
  - file: scheme placeholder

- **HTTP Fetch** - Network layer algorithms
  - HTTP request preparation
  - Response header processing
  - Redirect following (301, 302, 303, 307, 308)
  - Network error handling

- **Data URL Processing** - RFC 2397 implementation
  - MIME type parsing
  - Base64 decoding
  - Percent-decoding

##### WebIDL Integration (`src/fetch/webidl/`)
- **Global fetch()** - Fetch function entry point
- **Typed interfaces** - Request, Response, Headers with proper WebIDL bindings

##### Test Infrastructure (`tests/fetch/`)
- **MockServer** - Configurable mock HTTP server for testing
  - Route matching (exact, prefix, any)
  - Method-specific routing
  - Request recording
  - Preset response builders (json, text, html, redirect, cors, error)
  
- **Integration Tests** - Comprehensive test coverage
  - Headers operations
  - Request creation and cloning
  - Response creation and status handling
  - Data URL processing
  - Mock server interactions

##### WHATWG Specification Compliance
- Fetch Standard §4: HTTP Fetch
- Fetch Standard §5: Requests
- Fetch Standard §6: Responses
- Fetch Standard §8: Headers
- Fetch Standard §9: Body

#### Added - Quirks Mode and CSS Property Value Parser (v0.6.0 - 2025-11-26)

##### Quirks Mode Module (`src/quirks/`)
- **QuirksMode enum** - Document compatibility modes: `no_quirks`, `quirks`, `limited_quirks`
- **QuirksModeContext** - Context object for threading quirks mode through parsers
- **Property allowlists** - Hashless hex color and unitless length property lists per WHATWG Quirks spec
- **Selector quirks** - `:active`/`:hover` selector quirk analysis for quirks mode

##### CSS Property Value Parser (`src/css/`)
- **CSS Tokenizer** - CSS Syntax Module Level 3 tokenization
  - Token types: ident, function, hash, string, number, dimension, percentage, delim, whitespace
  - Zero-copy design (tokens are slices into source)
  - Line/column tracking for error messages
  
- **Color Parser** - CSS Color Level 4 value parsing
  - Hex colors: `#fff`, `#ffffff`, `#ffffffff`
  - RGB/RGBA: `rgb(255, 0, 0)`, `rgba(255, 0, 0, 0.5)`
  - Named colors: `red`, `blue`, `transparent`, etc.
  - Hashless hex quirk: `color: ff0000` → `#ff0000` in quirks mode
  
- **Length Parser** - CSS Values and Units Level 4 value parsing
  - Absolute units: px, cm, mm, in, pt, pc, Q
  - Font-relative: em, rem, ex, ch, lh, rlh
  - Viewport-relative: vw, vh, vmin, vmax, vi, vb
  - Percentages: `50%`
  - Unitless quirk: `width: 100` → `100px` in quirks mode
  
- **Property Parser Framework** - Property-level routing
  - PropertyValue tagged union (color, length, length_or_auto, keyword, ident)
  - CSS-wide keywords: inherit, initial, unset, revert, revert-layer
  - Property type classification for routing to correct parser
  - Quirks mode integration for both hashless hex and unitless length quirks

##### DOM Integration
- **Document quirks mode** - Added `quirks_mode` field to Document InternalState
  - `getQuirksMode()` / `setQuirksMode()` - Get/set document mode
  - `getQuirksModeContext()` - Get context for parser threading
  - `isQuirksMode()` / `isLimitedQuirksMode()` / `isNoQuirksMode()` - Mode checks
  
- **Selector MatchingContext** - Added `quirks_mode` field with `hasActiveHoverQuirk()`

##### WHATWG Specification Compliance
- Quirks Mode Standard §3.1: The hashless hex color quirk
- Quirks Mode Standard §3.2: The unitless length quirk  
- Quirks Mode Standard §3.3: The `:active` and `:hover` quirk
- CSS Syntax Module Level 3: Tokenization algorithms
- CSS Color Level 4: Color value parsing
- CSS Values and Units Level 4: Length value parsing

#### Added - WebIDL async_iterable Codegen Support (v0.5.1 - 2025-11-24)

##### WebIDL Code Generator
- **async_iterable<T> Declaration Support** (`webidl/codegen/`)
  - Added AsyncIterable type with valueType, keyType, and arguments fields
  - Parser extracts async_iterable declarations with iteration parameters
  - Generator creates async_iterable metadata in interface Meta
  - Auto-generates values() and getAsyncIterator() method bindings
  - Supports optional arguments (e.g., ReadableStreamIteratorOptions)
  
- **Generated Interface Metadata**
  - `async_iterable` metadata field with value_type and options_type
  - Automatic method registration for values() and getAsyncIterator()
  - V8-ready method bindings for async iteration protocol
  
- **Example Output** (ReadableStream)
  ```zig
  pub const async_iterable = .{
      .value_type = "*const anyopaque",
      .key_type = null,
      .options_type = "ReadableStreamIteratorOptions",
  };
  
  pub const methods = .{
      .{ "values", "call_values", 0 },
      .{ "getAsyncIterator", "call_getAsyncIterator", 0 },
  };
  ```

#### Added - Algorithm Context Architecture (v0.4.0 - 2025-11-24)

##### Core Infrastructure
- **Algorithm Vtable System** (`streams/internal/algorithm.zig`)
  - Vtable-based Algorithm abstraction replacing simple function pointers
  - Supports JavaScript callbacks (backward compatible)
  - Supports native Zig closures with captured context
  - Clean lifecycle management with deinit()
  - Type-safe algorithm invocation

- **V8 Resource Management** (`streams/internal/v8_resources.zig`)
  - V8 Global<> handle lifecycle management
  - Attaches V8 resources to stream lifetime
  - Automatic cleanup on stream close/error/cancel
  - Type-safe dispose functions

- **Iterator Protocol** (`streams/internal/iterator_record.zig`)
  - ECMAScript IteratorRecord (ES §27.1.1.2)
  - Full V8 integration for async iteration protocol
  - GetIterator, IteratorNext, IteratorComplete, IteratorValue, IteratorClose
  - Spec-compliant implementation with proper error handling

- **From Iterable Algorithm** (`streams/internal/from_iterable_algorithm.zig`)
  - Native pull/cancel algorithms for ReadableStream.from()
  - Captures iterator state in closure context
  - Promise-based async handling
  - Error propagation through controller

##### ReadableStream.from() Implementation
- **ReadableStream.call_from()** entry point
  - Creates ReadableStream from async iterable
  - Gets IteratorRecord from async iterable
  - Creates pull/cancel algorithms with captured state
  - Sets up ReadableStreamDefaultController with algorithms
  - Full error handling with proper cleanup

##### Runtime Integration
- **V8 Context Helpers** (`runtime/root.zig`)
  - `getIsolate(ctx)` - Extract V8 Isolate from runtime Context
  - `getV8Context(ctx)` - Extract V8 Context from runtime Context
  - Enables streams infrastructure to access V8 engine

- **V8 Type Exports** (`runtime/engines/v8/root.zig`)
  - Export V8 Function type for iterator protocol

##### Error Handling
- **Standardized Error Sets** across all stream implementations
  - Added `NoEventLoop` error to all stream ImplError definitions
  - Consistent error propagation patterns
  - Error controller + fulfill promise (not reject promise)

##### Documentation
- **Architecture Documentation** (`ALGORITHM_ARCHITECTURE.md`)
  - Comprehensive vtable pattern documentation
  - Memory management lifecycle
  - Error handling strategy
  - Performance characteristics
  - Real-world usage examples
  - Extension points and best practices

##### ReadableStream Async Iteration (v0.5.0 - 2025-11-24)

- **ReadableStreamAsyncIterator** (`streams/internal/readable_stream_async_iterator.zig`)
  - Data structure for iterating over ReadableStream chunks
  - `create()` - Initialize with reader and preventCancel option
  - `next()` - Returns Promise<{value, done}>
  - `returnEarly()` - Early termination with optional stream cancellation

- **Reader Algorithms** (`streams/internal/algorithms/reader_ops.zig`)
  - `acquireReadableStreamDefaultReader()` - Acquire reader lock
  - `readableStreamDefaultReaderRelease()` - Release reader lock
  - `readableStreamReaderGenericCancel()` - Cancel stream through reader
  - `getReaderEventLoop()` - Extract event loop for promise creation

- **ReadableStream Methods**
  - `call_values(options)` - Explicit async iteration with preventCancel option
  - `call_getAsyncIterator(options)` - Default async iterator (for-await-of support)

- **Promise Type Casting Pattern**
  - ReadResult and IteratorResult have identical structure
  - Safe zero-copy casting: AsyncPromise<ReadResult> → AsyncPromise<IteratorResult>
  - No transformation overhead

- **Documentation Updates**
  - Added "Async Iteration Pattern" section to ALGORITHM_ARCHITECTURE.md
  - Documented three-layer design (iterator, operations, entry points)
  - JavaScript usage examples with for-await-of
  - Spec compliance references (WHATWG Streams lines 602-661)

**Status**: ✅ Async iteration COMPLETE - Enables for-await-of loops over streams

**Testing**: Infrastructure tests complete. Integration tests require V8 runtime.

**Commits**:
- f24cae92 - feat(streams): add ReadableStreamAsyncIterator infrastructure (Phase 1 Part 1)
- ed2dfbe8 - feat(streams): document Phase 1 completion with integration TODOs
- 9b38fb67 - feat(streams): implement ReadableStream async iteration methods (Phase 2)
- d1bb6ad4 - feat(streams): complete async iteration support - Phases 3 & 4

**Status**: ✅ Algorithm architecture COMPLETE - First native Zig closure with captured context

**Testing**: Build succeeds. Integration tests deferred pending V8 test harness infrastructure.

**Commits**:
- f59f07e3 - feat(streams): complete ReadableStream.from() implementation (Phase 5)
- 723d506b - fix(streams): add NoEventLoop to ReadableStreamBYOBRequest error set

#### Added - BYOB (Bring Your Own Buffer) Streams

##### Core Functionality
- **ReadableByteStreamController** implementation with full WHATWG Streams spec compliance
  - `get_byobRequest` getter for accessing current BYOB request
  - `get_desiredSize` getter for calculating backpressure  
  - `call_close()` method to close the byte stream
  - `call_enqueue(chunk)` method to enqueue typed array chunks
  - `call_error(e)` method to error the stream
  - Zero-copy buffer operations via pull-into descriptors

- **ReadableStreamBYOBRequest** implementation
  - `get_view()` getter for accessing the buffer view being filled
  - `call_respond(bytesWritten)` method to signal bytes written
  - `call_respondWithNewView(view)` method to respond with different buffer
  - Automatic invalidation after response

- **ReadableStreamBYOBReader** implementation
  - `get_closed()` getter returning promise that fulfills when stream closes
  - `call_read(view, options)` method for reading into user-supplied buffers
  - `call_releaseLock()` method to release reader lock
  - `call_cancel(reason)` method to cancel stream
  - Read-into request queue management
  - Full V8 TypedArray validation (13 typed array types)
  - Zero-length buffer rejection
  - Detached buffer detection

##### Integration
- **ReadableStream** extended with BYOB support
  - `hasDefaultReader()` / `hasBYOBReader()` reader type checks
  - `getNumReadRequests()` / `getNumReadIntoRequests()` pending request counts
  - `fulfillReadRequest()` / `addReadRequest()` default reader operations
  - `addReadIntoRequest()` BYOB reader operations

- **ReadableStreamDefaultReader** extended for BYOB coordination
  - Helper functions for cross-component integration
  - Request queue management for controller access

##### Algorithms Implemented

- **Queue Management**
  - Byte stream queue with buffer/offset/length entries
  - Pull-into descriptor queue for zero-copy operations
  - Queue draining and backpressure calculation
  - Chunk enqueuing with buffer transfer

- **BYOB Operations**
  - `pullInto` - Initiate BYOB read into user buffer
  - `respond` - Signal bytes written to buffer
  - `respondWithNewView` - Replace buffer and respond
  - Pull-into descriptor management with reader type tracking

- **Integration Points**
  - Default reader request fulfillment from byte queue
  - BYOB reader request fulfillment from pull-into descriptors
  - Cross-reader request processing and queue management
  - Stream state coordination (readable/closed/errored)

##### Architecture

- **Zero-Copy Design**
  - Pull-into descriptors track buffer ownership
  - ArrayBuffer transfer for detached buffer handling
  - View construction placeholders for runtime integration

- **Reader Type Management**
  - Union type for default vs BYOB readers
  - Reader-specific request queues
  - Proper lock/release semantics

- **Spec Compliance**
  - All WHATWG Streams algorithms implemented precisely
  - Step-by-step spec comments throughout
  - Proper error handling and edge cases

##### Runtime Integration (v0.2.0 - 2025-11-24)

- **ArrayBufferView Introspection** (`runtime/arraybuffer_view.zig`)
  - ViewType enum for all TypedArray types
  - ViewMetadata struct with buffer/offset/length/type information
  - Helper functions: getViewElementSize, getViewByteOffset, getViewByteLength
  - Detachment detection: isViewDetached
  - Type identification: getViewConstructor
  - Buffer extraction: extractViewBuffer
  - Test helpers for creating mock views
  - Clean API for spec-level code to use
  - V8 integration points clearly marked

- **Promise Integration Infrastructure** (`streams/internal/read_into_request_promise.zig`)
  - ReadIntoRequestWithPromise for promise-based BYOB reads
  - Wraps AsyncPromise<ReadIntoResult>
  - chunk_steps, close_steps, error_steps callbacks
  - ReadIntoCallbacks for compatibility layer
  - Test coverage for fulfillment scenarios

- **Integration Documentation** (`streams/PROMISE_INTEGRATION.md`)
  - Complete promise integration roadmap
  - Phase 1 (infrastructure): ✅ COMPLETE
  - Phase 2 (promise integration): ✅ COMPLETE
  - Phase 3 (error handling): ✅ COMPLETE  
  - Phase 4 (V8 integration): 🔴 DEFERRED to v0.3.0
  - API examples and testing strategy
  - Clear V8 integration requirements

- **ReadableStreamBYOBReader Promise Integration** (Phase 2 & 3 - 2025-11-24)
  - Added event_loop integration to InternalState
  - Created promise-aware callback functions (promiseChunkSteps, promiseCloseSteps, promiseErrorSteps)
  - Updated call_read() to return AsyncPromise<ReadIntoResult>
  - Updated get_closed() to return closed_promise
  - Full error propagation with webidl.errors.Exception conversion
  - Promise fulfillment with ReadIntoResult { view, done }
  - Promise rejection with proper Exception types
  - Graceful error handling with fallback to TypeError

- **V8 TypedArray Integration** (Phase 4 - 2025-11-24)
  - C++ V8 wrappers for all 13 TypedArray types (v8_wrapper.cpp)
  - Zig FFI bindings for TypedArray introspection (ffi.zig)
  - Full ArrayBufferView V8 integration (arraybuffer_view.zig)
  - Type detection for Uint8Array, Int8Array, Uint16Array, Int16Array, etc.
  - Metadata extraction: buffer, byteLength, byteOffset, length
  - Buffer detachment detection via V8 APIs
  - ReadableStreamBYOBReader validation (zero-length, detached buffers)
  - Interface event loop parameter threading

**Status**: ✅ BYOB infrastructure COMPLETE for v0.3.0

#### Added - WritableStream

##### Core Functionality
- **WritableStream** implementation with full WHATWG Streams spec compliance
  - Constructor accepting `UnderlyingSink` and `QueuingStrategy`
  - `locked` getter to check stream lock status
  - `abort(reason)` method to abort the stream
  - `close()` method to close the stream
  - `getWriter()` method to acquire exclusive writer

- **WritableStreamDefaultWriter** implementation
  - `closed` getter returning promise that fulfills when stream closes
  - `desiredSize` getter returning HWM - queue total size
  - `ready` getter returning promise for backpressure signaling
  - `write(chunk)` method queuing writes with promise return
  - `close()` method to close writer's stream
  - `abort(reason)` method to abort writer's stream
  - `releaseLock()` method to release writer lock

- **WritableStreamDefaultController** implementation
  - `signal` getter returning AbortSignal
  - `error(e)` method to error the stream
  - Internal queue management with QueueWithSizes
  - Backpressure calculation and signaling
  - Write request tracking and processing

##### Algorithms Implemented

- **Write Queue Processing**
  - `WritableStreamDefaultControllerWrite` - Queue write operations
  - `WritableStreamDefaultControllerAdvanceQueueIfNeeded` - Process queue
  - `WritableStreamDefaultControllerProcessWrite` - Execute writes
  - `WritableStreamDefaultControllerFinishWrite` - Complete writes
  - WriteRequest tracking with promise resolution

- **Backpressure Management**
  - `WritableStreamDefaultControllerUpdateBackpressure` - Calculate backpressure
  - Desired size calculation: `highWaterMark - queueTotalSize`
  - Ready promise management (pending/fulfilled based on backpressure)
  - Automatic promise re-initialization when backpressure re-applied

- **Error Handling**
  - `WritableStreamStartErroring` - Begin error state transition
  - `WritableStreamFinishErroring` - Complete error state transition
  - Error propagation to all pending write promises
  - State machine: `writable` → `erroring` → `errored`
  - Ready and closed promise rejection on error

- **Close Processing**
  - `WritableStreamDefaultControllerProcessClose` - Process close operations
  - `WritableStreamDefaultControllerFinishClose` - Complete close
  - Queue draining before close
  - Close sentinel handling
  - State transition to `closed`

##### Infrastructure

- **WriteRequest** - Write request record with chunk and promise
  - Tracked in stream's `write_requests` queue
  - Promise fulfilled when underlying sink write completes
  - Promise rejected on stream error

- **InternalState** - Complete internal state tracking
  - `write_requests` - List of pending write requests
  - `in_flight_write_request` - Currently executing write
  - `close_request` - Pending close promise
  - `in_flight_close_request` - Executing close promise
  - `backpressure` - Backpressure flag
  - `state` - Stream state (writable/closed/erroring/errored)

- **Promise Management**
  - AsyncPromise integration for all asynchronous operations
  - EventLoop integration for promise scheduling
  - Proper promise lifecycle (pending → fulfilled/rejected)
  - Promise cleanup on stream destruction

##### Spec Compliance

- **~85% WHATWG Streams spec compliant**
  - Complete state machine implementation
  - Full queue processing logic
  - Comprehensive error handling
  - Backpressure calculation and signaling
  - Promise lifecycle management

- **Remaining Work** (runtime-dependent)
  - Actual underlying sink callback invocation
  - Strategy size algorithm callback invocation
  - Full AbortController/AbortSignal implementation

#### Documentation

- Added comprehensive WritableStream test plan (`tests/WRITABLE_STREAM_TEST_PLAN.md`)
  - 50+ test cases defined
  - Integration test scenarios
  - Memory safety test requirements
  - Coverage goals: >90% line, >85% branch, 100% function

#### Technical Details

##### Memory Management
- Zero memory leaks with proper `defer` and `errdefer` usage
- All allocations tracked through allocator parameter threading
- Testing with `std.testing.allocator` for leak detection

##### Performance
- O(1) write enqueue
- O(1) queue processing per write
- O(1) backpressure calculation
- O(n) error handling (n = pending writes)

##### State Machine
```
writable ──write──> writable (with queued writes)
         ──error──> erroring ──drain──> errored
         ──close──> closing ──drain──> closed
```

#### Commits

This release includes the following commits:

```
0158e7c1 - feat(streams): implement promise re-initialization for backpressure changes
680251b6 - feat(streams): implement chunk size calculation and AbortController integration
19572687 - feat(streams): implement error handling and close processing algorithms
79842753 - feat(streams): implement backpressure calculation and ready promise updates
46e9725e - feat(streams): implement WriteRequest tracking and write queue processing
999dac32 - feat(streams): update WriteRequest to use AsyncPromise and integrate with WritableStream
d18c09fd - refactor(streams): use internal streams validation and improve code clarity
```

#### Breaking Changes

None - This is the initial WritableStream implementation.

#### Deprecations

None

#### Known Issues

- Underlying sink callbacks (write/close/abort) are placeholders awaiting runtime support
- AbortController is a stub implementation
- Strategy size algorithm callback not invoked (uses size passed to write())
- Promise re-initialization may need optimization for high-frequency backpressure changes

#### Migration Guide

Not applicable - initial implementation.

[Unreleased]: https://github.com/zig-whatwg/crane/compare/v0.1.0...HEAD
[0.1.0]: https://github.com/zig-whatwg/crane/releases/tag/v0.1.0
