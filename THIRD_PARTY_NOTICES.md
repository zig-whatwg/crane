# Third-party notices

Crane is MIT-licensed (see `LICENSE`). The following files contain code derived from other projects under their own licenses.

## Code translated from other engines

### `src/html/execcommand/visible_position.zig`

- Upstream project: Chromium (Blink), https://github.com/chromium/chromium
- Revision: `a7b97d6a9a7f7f897c77e2a6218e4cdcb136a099`
- Upstream files:
  - `third_party/blink/renderer/core/editing/visible_units.cc`
  - `third_party/blink/renderer/core/editing/editing_utilities.cc`
  - `third_party/blink/renderer/core/editing/position_units.cc`
- What was derived: the candidate and editing-boundary functions, `mostBackwardCaretPosition` through `previousPositionOf`. Each one names the Blink function it follows.
- License: BSD-2-Clause (Apple), text A below. Copyright lines:
  - `visible_units.cc`, `position_units.cc`: Copyright (C) 2004, 2005, 2006, 2007, 2008, 2009 Apple Inc. All rights reserved.
  - `editing_utilities.cc`: Copyright (C) 2004, 2005, 2006, 2007 Apple Inc. All rights reserved.

### `src/html/user_input.zig` (`filterNumberText`)

- Upstream project: Chromium (Blink), https://github.com/chromium/chromium
- Revision: `a7b97d6a9a7f7f897c77e2a6218e4cdcb136a099`
- Upstream file: `third_party/blink/renderer/core/html/forms/number_input_type.cc`, `NumberInputType::FilterBeforeTextInserted`
- License: BSD-3-Clause (Google), text B below. Copyright lines:
  - Copyright (C) 2010 Google Inc. All rights reserved.
  - Copyright (C) 2011 Apple Inc. All rights reserved.

### `src/runtime/engines/v8/cross_origin.zig` (`securityErrorMessage`)

- Upstream project: Chromium (Blink), https://github.com/chromium/chromium
- Revision: `671d6af90da4ab79e89cabbd7220cae70025cc11`
- Upstream files:
  - `third_party/blink/renderer/platform/bindings/exception_messages.cc`: `ExceptionMessages::AddContextToMessage`, `FailedToGetNamed`, `FailedToSetNamed`, `FailedToDeleteNamed`, `FailedToGetIndexed`, `FailedToSetIndexed`, `FailedToDeleteIndexed`, `OptionalNameProperty`, `OptionalIndexProperty`
  - `third_party/blink/renderer/core/frame/dom_window.cc`: `DOMWindow::SanitizedCrossDomainAccessErrorMessage`
- What was derived: the text of a cross-origin SecurityError's message - the access's context ("Failed to read a named property '<name>' from '<interface>': ") and the detail ("Blocked a frame with origin "<origin>" from accessing a cross-origin frame."), as message strings only.
- License: BSD-3-Clause. `exception_messages.cc`: text B below, with its own copyright line, Copyright (C) 2013 Google Inc. All rights reserved. `dom_window.cc`: Chromium's `LICENSE`, text C below (Copyright 2014 The Chromium Authors).

### `src/devtools/dom_editor.zig`

- Upstream project: Chromium (Blink), https://chromium.googlesource.com/chromium/src
- Revision: tag `157.0.8103.78` (commit `4b3d0dabb8250b6f152d2d85d79e7706e309d087`)
- Upstream files:
  - `third_party/blink/renderer/core/inspector/dom_editor.cc`: `DOMEditor` and its actions (`RemoveChildAction`, `InsertBeforeAction`, `RemoveAttributeAction`, `SetAttributeAction`, `SetOuterHTMLAction`, `ReplaceChildNodeAction`, `SetNodeValueAction`)
  - `third_party/blink/renderer/core/inspector/inspector_history.cc`: `InspectorHistory` (`Perform`, `AppendPerformedAction`, `MarkUndoableState`, `Undo`, `Redo`, `Reset`) and `UndoableStateMark`
- What was derived: the DOM agent's undoable edits and their history, translated action by action.
- License: BSD-3-Clause (Google), text B below. Copyright line (both files): Copyright (C) 2012 Google Inc. All rights reserved.

### `src/devtools/dom_patch.zig`

- Upstream project: Chromium (Blink), https://chromium.googlesource.com/chromium/src
- Revision: tag `157.0.8103.78` (commit `4b3d0dabb8250b6f152d2d85d79e7706e309d087`; Chrome for Testing 157, the CDP pin's Chrome)
- Upstream file: `third_party/blink/renderer/core/inspector/dom_patch_support.cc`: `DOMPatchSupport::PatchDocument`, `PatchNode`, `InnerPatchNode`, `Diff`, `InnerPatchChildren`, `CreateDigest`, `InsertBeforeAndMarkAsUsed`, `RemoveChildAndMoveToNew`, `MarkNodeAsUsed`
- What was derived: DOM.setOuterHTML's digest-based patch (the diff of old and new children, the merges, the moves), translated function by function.
- License: BSD-3-Clause (Google), text B below. Copyright line: Copyright (C) 2012 Google Inc. All rights reserved.

### `src/html/file_selection.zig`

- Upstream project: Chromium, https://chromium.googlesource.com/chromium/src
- Revision: tag `157.0.8103.78` (commit `4b3d0dabb8250b6f152d2d85d79e7706e309d087`)
- Upstream file: `net/base/mime_util.cc`: the tables `kPrimaryMappings` and `kSecondaryMappings` (the MIME type for a file extension that `GetWellKnownMimeTypeFromExtension` reads, and so Blink's `File::CreateForUserProvidedFile`)
- What was derived: the two tables' entries, in their order, as data.
- License: BSD-3-Clause, Chromium's `LICENSE`, text C below. Copyright line: Copyright 2012 The Chromium Authors.

### `src/dom/accessibility_roles.zig`

- Upstream project: Chromium, https://chromium.googlesource.com/chromium/src
- Revision: tag `157.0.8103.78` (commit `4b3d0dabb8250b6f152d2d85d79e7706e309d087`; Chrome for Testing 157, the CDP pin's Chrome)
- Upstream files:
  - `ui/accessibility/ax_enums.mojom`: `enum Role`, every name and its integer value (CDP's `chromeRole`)
  - `third_party/blink/renderer/core/html/aria_properties.json5`: each ARIA role's `internalRoles`, which `third_party/blink/renderer/build/scripts/make_ax_utilities.py` turns into `InternalRoleToAriaRole` (the ARIA name CDP sends as an AXNode's `role`)
- What was derived: the role enumeration with its values, and the internal-role-to-ARIA-name table, as data.
- License: BSD-3-Clause, Chromium's `LICENSE`, text C below. Copyright lines: Copyright 2018 The Chromium Authors (`ax_enums.mojom`); `aria_properties.json5` carries no header of its own and is under Chromium's `LICENSE` (Copyright The Chromium Authors).

### `src/devtools/mcp/schemas/tools.json`

- Upstream project: chrome-devtools-mcp, https://github.com/ChromeDevTools/chrome-devtools-mcp
- Revision: tag `chrome-devtools-mcp-v1.13.0` (commit `b1e35e3ab1774664dfc66a2cb813a392535fe160`)
- Upstream files: `src/tools/*.ts` (the tool definitions: names, descriptions, input schemas, annotations), as its own server serializes them in its `tools/list` answer
- What was derived: the definitions, copied without change, so Crane's built-in MCP server offers the same tools with the same schemas (lane mcp1; design `tmp/plans/mcp1-design.md` 2.3).
- License: Apache-2.0. Copyright lines: Copyright 2025 Google LLC, Copyright 2026 Google LLC. The license text is kept beside the file: `src/devtools/mcp/schemas/LICENSE`; the project has no NOTICE file.

### `src/devtools/mcp/*.zig`, `src/devtools/mcp/tools/*.zig` (translated)

- Upstream project: chrome-devtools-mcp, https://github.com/ChromeDevTools/chrome-devtools-mcp, tag `chrome-devtools-mcp-v1.13.0` (commit `b1e35e3ab1774664dfc66a2cb813a392535fe160`)
- Upstream files: `src/McpResponse.ts` (format, pagination, heap snapshot formatting, css styles formatting), `src/McpContext.ts`, `src/McpPage.ts` (getElementByUid, waitForTextOnPage, getMatchedStylesForUid), `src/ToolHandler.ts`, `src/tools/pages.ts`, `src/tools/console.ts`, `src/tools/script.ts`, `src/tools/network.ts`, `src/tools/snapshot.ts`, `src/tools/css.ts`, `src/TextSnapshot.ts`, `src/formatters/SnapshotFormatter.ts`, `src/formatters/CssFormatter.ts`, `src/collectors/PageCollector.ts`, `src/formatters/ConsoleFormatter.ts`, `src/formatters/RemoteObjectFormatter.ts`, `src/formatters/NetworkFormatter.ts`, `src/formatters/HeapSnapshotFormatter.ts`, `src/processors/HeapSnapshotManager.ts`, `src/utils/bytes.ts`, `src/devtools/DevtoolsUtils.ts` (SymbolizedError, waitForSourceMaps), `src/utils/WaitForHelper.ts`, `src/utils/url.ts`, `src/utils/text.ts`, `src/utils/pagination.ts`, `src/utils/resourceType.ts`, `src/utils/files.ts` (resolveCanonicalPath), `src/utils/logger.ts` (escapeForLog), `src/index.ts` (the roots: #combinedRoots, #updateRoots, #getContext), `src/tools/input.ts` (upload_file), `src/tools/emulation.ts` and `src/McpPage.ts` (emulate, emulationSettings), `src/McpResponse.ts` (the emulation lines), `src/tools/pages.ts` (resize_page), `src/LogpointManager.ts`, `src/formatters/LogpointFormatter.ts`, `src/tools/logpoints.ts` (set_logpoints), `src/devtools/DevtoolsUtils.ts` (createTargetUniverse), `src/tools/memory.ts` (takeHeapSnapshot, heap snapshot analysis tools), `src/utils/url.ts` (validateUrlPatterns, hasNamedGroup, hasPartialIpv4Hostname), `src/utils/network.ts` (validateUrlNotBlocked, validateNetworkUrl, fetchWithValidatedRedirects), `src/utils/logger.ts` (redactUrlForLogging), `src/McpPage.ts` (emulate's refusal under network blocking), `src/config/puppeteer-options.ts` (--blockedUrlPattern, --allowedUrlPattern)
- What was derived: the tools' behaviour and answer formats, translated statement by statement into Zig where the output must match (the differential suite compares the two servers); the evaluate_script wrapper function's JavaScript is copied; the path policy (paths.zig: validatePath, saveFile, ensureExtension, loadResource, validateAndResolvePathOrUrl) translated the same way.
- License: Apache-2.0 (text: `src/devtools/mcp/schemas/LICENSE`). Copyright line: Copyright 2025 Google LLC, Copyright 2026 Google LLC.

### `src/devtools/mcp/source_map.zig`, `src/devtools/mcp/js_scopes.zig`, `src/devtools/mcp/logpoints.zig`, `src/devtools/mcp/heap_snapshot.zig`, `src/devtools/mcp/heap_formatter.zig`, `src/devtools/mcp/css_styles.zig` (reproduced)

- Upstream project: Chrome DevTools Frontend (`devtools-frontend`, bundled in `chrome-devtools-mcp` v1.13.0), https://chromium.googlesource.com/devtools/devtools-frontend
- Upstream files: `front_end/core/sdk/SourceMap.ts` (`parseSourceMap`, `SourceMap`, `SourceMapEntry`, `TokenIterator`, `findEntry`, `findEntryRanges`, `sourceLineMapping`, `findReverseEntries`, `compatibleForURL`), `front_end/core/sdk/SourceMapRangeMappings.ts` (`decodeRangeMappings`, `interpolateOriginalPosition`), `front_end/core/common/ParsedURL.ts` (`ParsedURL.completeURL`, `ParsedURL.isRelativeURL`, `normalizePath`), `front_end/core/sdk/SourceMapManager.ts`, `front_end/core/sdk/Script.ts` (`isInlineScript`, `rawLocationToRelativeLocation`, `relativeLocationToRawLocation`), `front_end/models/bindings/CompilerScriptMapping.ts`, `front_end/models/bindings/DebuggerWorkspaceBinding.ts` (`normalizeUILocation`), `front_end/models/breakpoints/BreakpointManager.ts` (`Breakpoint`, `ModelBreakpoint`, `Storage.computeId`, `backendCondition`), `front_end/models/source_map_scopes/NamesResolver.ts` (`findScopeChain`, `scopeIdentifiers`, `resolveScope`, `resolveSourceName`, `extractIdentifier`, `toScopeVariableMapping`, `allVariablesAtPosition`), `front_end/entrypoints/formatter_worker/ScopeParser.ts` (lexical scope tree and binding analysis), `front_end/entrypoints/formatter_worker/Substitute.ts` (`computeSubstitutionMap`, `substituteExpression`), `front_end/models/heap_snapshot/HeapSnapshotModel.ts` (`Node`, `Edge`, `StaticData`: the serialized items' shapes), `front_end/entrypoints/heap_snapshot_worker/HeapSnapshot.ts`, `front_end/entrypoints/heap_snapshot_worker/JSHeapSnapshot.ts`, and `front_end/entrypoints/heap_snapshot_worker/ContextAnalyzer.ts` (V8 heap snapshot graph, retainers, DOM detachedness propagation, shallow size transfer, Lengauer-Tarjan dominators and retained sizes, BFS distances, interface inference, native context attribution, statistics, aggregates, filters, edge/retainer providers, retaining paths, duplicate strings, object queries, cross-snapshot diff, closure context dead-field analysis), `front_end/core/sdk/CSSMatchedStyles.ts` (`cleanUserAgentPayload`, `NodeCascade`, `DOMInheritanceCascade`, property overload state), `front_end/core/sdk/DOMModel.ts` (`DOMNode.simpleSelector`), `front_end/core/i18n/ByteUtilities.ts` and `front_end/core/i18n/NumberFormatter.ts` (`formatBytesToKb`)
- What was derived: Source Map V3 parsing, URL completion, forward/reverse lookup, workspace normalization, breakpoint state management, minified variable name resolution and expression substitution, and V8 heap snapshot analysis and byte formatting reproduced in Zig.
- License: BSD-3-Clause, Chromium's `LICENSE`, text C below. Copyright line: Copyright The Chromium Authors.

### `src/devtools/mcp/network.zig` `allowed_headers` (copied)

- Upstream project: Chrome DevTools Frontend (`devtools-frontend`), https://chromium.googlesource.com/devtools/devtools-frontend, commit `9ce9e7a16f1910fdf263b030fbc6521b833fb48d` (the `third_party/devtools-frontend` submodule of `chrome-devtools-mcp` v1.13.0)
- Upstream file: `front_end/models/ai_assistance/data_formatters/NetworkRequestFormatter.ts` (`allowedHeaders`, `allowHeader`, `sanitizeHeaders`)
- What was derived: the allowlist of header names whose values `--redactNetworkHeaders` keeps (copied, as data), and the rule that every other header's value reads `<redacted>` (reproduced).
- License: BSD-3-Clause, Chromium's `LICENSE`, text C below. Copyright line: Copyright 2025 The Chromium Authors.

### `src/devtools/mcp/console.zig`, `network.zig`, `tools/script.zig`, `snapshot.zig`, `elements.zig`, `query.zig`, `tools/snapshot.zig`, `tools/input.zig`, `tools/emulation.zig` (translated)

- Upstream project: Puppeteer, https://github.com/puppeteer/puppeteer, npm `puppeteer-core` 25.17.0
- Upstream files: `src/cdp/utils.ts` (createConsoleMessage, valueFromJSHandle, valueFromRemoteObjectReference, valueFromPrimitiveRemoteObject, createEvaluationError, getErrorDetails), `src/cdp/Page.ts` (#onConsoleAPI, #onLogEntryAdded, captureHeapSnapshot), `src/cdp/ExecutionContext.ts` (#evaluate, rewriteError), `src/cdp/HTTPRequest.ts`, `src/cdp/HTTPResponse.ts`, `src/cdp/NetworkManager.ts` (setUserAgent, setExtraHTTPHeaders, emulateNetworkConditions), `src/cdp/PredefinedNetworkConditions.ts`, `src/cdp/EmulationManager.ts` (emulateViewport, emulateCPUThrottling, setGeolocation, emulateMediaFeatures), `src/util/httpUtils.ts` (normalizeHeaderValue), `src/cdp/Accessibility.ts` (snapshot, AXNode: isInteresting, isLeafNode, serialize), `src/cdp/ElementHandle.ts` (queryAXTree, contentFrame, uploadFile - its two evaluated callbacks copied from `lib/puppeteer/cdp/ElementHandle.js`), `src/cdp/IsolatedWorld.ts` (adoptBackendNode), `src/cdp/FrameManager.ts` (the worlds of a frame's contexts), `src/common/AriaQueryHandler.ts` (parseARIASelector), `src/common/QueryHandler.ts`, `src/api/locators/locators.ts` (RaceLocator's timeout, RETRY_DELAY, retryAndRaceWithSignalAndTimer; copied as page functions into `tools/input.zig`: #waitForEnabledIfNeeded's condition and #fill's classification, typeable step and fillDirectly), `src/api/ElementHandle.ts` (copied as page functions into `tools/input.zig`: select, focus), `src/cdp/TargetManager.ts` (#maybeSetupNetworkConditions, isUrlAllowed: the URL rules each attached session gets)
- What was derived: how Puppeteer turns CDP events and answers into console messages, requests, responses, evaluation errors, accessibility snapshots and text queries - the model chrome-devtools-mcp's formatters print - translated into Zig; and the locator's waits and fills (tag `puppeteer-core-v25.17.0`, commit f255d2374e24a24880d4c37582d53f422377c7d4), whose page functions `tools/input.zig` copies, their throws answered as values so an attempt can be made again (lane mcp3, 2026-11-27).
- License: Apache-2.0 (the same text as above). Copyright lines: Copyright 2017 Google Inc., Copyright 2018 Google Inc. (Accessibility), Copyright 2019 Google Inc. (ElementHandle, IsolatedWorld), Copyright 2020 Google Inc. (AriaQueryHandler), Copyright 2023 Google Inc. (QueryHandler; src/api/locators/locators.ts and src/api/ElementHandle.ts at puppeteer-core-v25.17.0); the published `lib/puppeteer/api/locators/locators.js` carries no line of its own and is under Puppeteer's LICENSE (Apache-2.0).

### `src/devtools/mcp/injected/text_query.js` (copied)

- Upstream project: Puppeteer, https://github.com/puppeteer/puppeteer, npm `puppeteer-core` 25.17.0
- Upstream files: `lib/puppeteer/injected/TextContent.js` and `lib/puppeteer/injected/TextQuerySelector.js` (built from `src/injected/TextContent.ts` and `src/injected/TextQuerySelector.ts`)
- What was derived: the code, copied without change but for its `export` keywords, joined into one expression that returns `textQuerySelectorAll` - what Puppeteer's `text/` query runs in a frame's utility world (wait_for).
- License: Apache-2.0 (the same text as above). Copyright line: Copyright 2022 Google Inc.

### `tests/wpt_runner/resources/testdriver-vendor.js` (wptrunner's testdriver client; copied)

- Upstream project: web-platform-tests, https://github.com/web-platform-tests/wpt
- Revision: `dbb019b7c929ad7a7f49ae83b06ac45f8bcc062b` (the revision of Crane's WPT checkout)
- Upstream file: `tools/wptrunner/wptrunner/testdriver-extra.js` (`is_test_context`, `rand_int`, `to_hex`, `get_window_id`, `get_context`, `get_selector`, `get_selector_array`, `create_context_action`, and the `test_driver_internal` functions for click, send_keys, action_sequence, the window, cookie, computed accessibility, set_permission and WebAuthn actions, `bidi.permissions.set_permission` and `bidi.emulation.set_geolocation_override`)
- What was derived: those functions, copied without change; `create_action` sends the message through the runner's native rather than wptrunner's message queue. They turn a test_driver call into the action message wptrunner's client sends its executor (an element as its selector array and context, a window as its testdriver window id), which Crane's runner runs through its WebDriver remote end as wptrunner's executor runs it (lanes loaf2, queue 53, and vendor1, GH #283).
- License: BSD-3-Clause, text D below. Copyright line: Copyright © web-platform-tests contributors.

### `src/devtools/mcp/json_error.zig` (translated)

- Upstream project: V8, https://github.com/v8/v8
- Revision: tag `14.1.146.11` (the V8 of Node v25.2.1, which runs chrome-devtools-mcp, the reference of Crane's MCP server, on the differential's host)
- Upstream files: `src/json/json-parser.cc` and `src/json/json-parser.h` (`JsonParser::ParseJson`, `ParseJsonValueRecursive`, `ParseJsonObject`, `ParseJsonArray`, `ScanLiteral`, `ParseJsonNumberAsDoubleOrSmi`, `ScanJsonString`, `ScanJsonPropertyKey`, `ScanUnicodeCharacter`, `SkipWhitespace`, `Expect`, `ExpectNext`, `Check`, `ReportUnexpectedCharacter`, `ReportUnexpectedToken`, `LookUpErrorMessageForJsonToken`, `GetErrorMessageWithEllipses`, `IsSpecialString`, `CalculateFileLocation`, `GetOneCharJsonToken`, `GetJsonScanFlags`), `src/common/message-template.h` (the `JsonParse*` templates)
- What was derived: where JSON.parse finds a syntax error and the SyntaxError message V8 writes for it (lane mcp4, queue item 37), translated into Zig with the value building left out.
- License: BSD-3-Clause, V8's `LICENSE`, text E below. Copyright line: Copyright 2016 the V8 project authors. All rights reserved.

### `src/devtools/mcp/ajv.zig` (translated)

- Upstream project: ajv, https://github.com/ajv-validator/ajv
- Revision: tag `v6.15.0` (the ajv chrome-devtools-mcp v1.13.0 bundles, per its `third_party/THIRD_PARTY_NOTICES`)
- Upstream files: `lib/compile/rules.js`, `lib/compile/util.js` (`checkDataType`, `getProperty`, `escapeQuotes`, `schemaHasRules`, `ucs2length`), `lib/ajv.js` (`errorsText`), and the keyword templates `lib/dotjs/validate.jst`, `_limit.jst`, `_limitItems.jst`, `_limitLength.jst`, `_limitProperties.jst`, `multipleOf.jst`, `items.jst`, `contains.jst`, `uniqueItems.jst`, `required.jst`, `dependencies.jst`, `properties.jst`, `const.jst`, `enum.jst`, `not.jst`, `anyOf.jst`, `oneOf.jst`, `allOf.jst`, `if.jst`, `ref.jst`
- What was derived: the order ajv checks a JSON Schema's keywords in, where it stops, the data paths and the English messages of its errors (lane mcp4, [ruling mcp4-4]), translated into Zig.
- License: MIT, text F below. Copyright line: Copyright (c) 2015-2017 Evgeny Poberezkin.

### `src/platform/kit/curl/boringssl/verify.cc` (reproduced)

- Upstream project: Chromium, https://chromium.googlesource.com/chromium/src, tag `157.0.8103.51`
- Upstream files: `net/cert/cert_verify_proc_builtin.cc` (`TryBuildPath`, `kMinRsaModulusLengthBits`, `kPathBuilderIterationLimit`, `PathBuilderDelegateImpl`'s `SimplePathBuilderDelegate` base) and `net/cert/x509_util.cc` (`DefaultParseCertificateOptions`)
- What was derived: how Chrome runs BoringSSL's pki path builder for a TLS server's certificates - the trust store, the server's certificates as an issuer source, KeyPurpose SERVER_AUTH, anyPolicy, an iteration limit of 20, a 1024-bit RSA floor, no SHA-1, serial numbers over 20 bytes accepted - reproduced in Crane's C++ over BoringSSL's pki (pinned, Apache-2.0; see below).
- License: BSD-3-Clause, Chromium's `LICENSE`, text C below. Copyright lines: Copyright 2017 The Chromium Authors (`cert_verify_proc_builtin.cc`), Copyright 2012 The Chromium Authors (`x509_util.cc`).

### `src/platform/kit/curl/chrome_tls.zig` (reproduced)

- Upstream project: Chromium, https://chromium.googlesource.com/chromium/src, tag `157.0.8103.51`
- Upstream files: `net/socket/ssl_client_socket_impl.cc` (`SSLContext::SSLContext`, `SSLClientSocketImpl::Init`, `kVerifyPrefs`, `ConfigureEch`), `net/ssl/cert_compression.cc` (`DecompressBrotliCert`, `ConfigureCertificateCompression`), `net/ssl/ssl_config_service.cc` (`ShouldAdvertiseTrustAnchorIDs`, `SelectAllTrustAnchorIDs`), `net/http/http_network_session.cc` (ALPS for HTTP/2 with empty data), `net/socket/connect_job_params_factory.cc` (the proxy hop's TLS)
- What was derived: the BoringSSL settings Chrome gives each TLS connection - groups and key shares, the cipher list, the signature algorithm preferences, ALPS, OCSP and SCT requests, ECH GREASE, extension permutation, trust anchor IDs, GREASE, Brotli certificate decompression - reproduced in Zig over BoringSSL's API.
- License: BSD-3-Clause, Chromium's `LICENSE`, text C below. Copyright lines: Copyright 2012 The Chromium Authors (`ssl_client_socket_impl.cc`, `ssl_config_service.cc`, `http_network_session.cc`), Copyright 2020 The Chromium Authors (`cert_compression.cc`), Copyright 2024 The Chromium Authors (`connect_job_params_factory.cc`).

### `src/platform/kit/curl/chrome_trust_anchor_ids.zig` (copied data)

- Upstream project: Chromium, https://chromium.googlesource.com/chromium/src, tag `157.0.8103.51`
- Upstream file: `net/data/ssl/chrome_root_store/root_store.textproto` (version_major 42)
- What was copied: the 28 `trust_anchor_id` values of its `trust_anchors` and `additional_certs` entries, with each entry's `sha256_hex`.
- License: BSD-3-Clause, Chromium's `LICENSE`, text C below. Copyright line: Copyright The Chromium Authors.

### `src/fetch/network/header_map_order.zig` (`rapidhashFolded`; translated)

- Upstream project: rapidhash, https://github.com/Nicoshev/rapidhash, as Chromium carries it
- Revision: Chromium tag `157.0.8103.51`, `third_party/rapidhash/rapidhash.h` (`rapidhash_internal`, `rapid_mix`, `rapid_mul128`, `RAPID_SEED`, `rapid_secret`), read through Blink's `CaseFoldingHashReader<LChar>` (`third_party/blink/renderer/platform/wtf/text/case_folding_hash.h`, LGPL: its reading order reproduced, no code of it copied)
- What was derived: the hash Blink's HTTPHeaderMap keys a header name by, so Crane can send a document's request fields in the order Chrome's renderer does (lane net2, queue 247), translated into Zig. The map's probing and growth (WTF `hash_table.h`, LGPL) are reproduced from their description, not copied.
- License: BSD-2-Clause; the notice is reproduced in full at the translated block. Copyright line: Copyright (C) 2024 Nicolas De Carli (based on 'wyhash', by Wang Yi).

## Vendored and pinned dependencies

These are listed here by reference. Their license texts are kept beside them:

- Brotli (MIT): `src/platform/kit/brotli/LICENSE`, with the version and commit in `src/platform/kit/brotli/README.md`.
- libjpeg-turbo (IJG and BSD-style): `src/platform/kit/image_codecs/licenses/libjpeg-turbo-LICENSE.md` and `src/platform/kit/image_codecs/licenses/README.ijg`. This software is based in part on the work of the Independent JPEG Group.
- NanoSVG (zlib): `src/platform/kit/image_codecs/licenses/nanosvg-LICENSE.txt`.
- Expat (MIT): `src/platform/kit/image_codecs/licenses/expat-LICENSE.txt`.

Versions and commits for the image codecs are in `src/platform/kit/image_codecs/README.md`.

- Chrome DevTools Protocol definitions (BSD-3-Clause, Copyright 2014 The Chromium Authors): `specs/devtools-protocol/browser_protocol.json` and `js_protocol.json`, from the `devtools-protocol` npm package 0.0.1717327, license text in `specs/devtools-protocol/LICENSE`, version and checksums in `specs/devtools-protocol/PIN.md`. The types generated from them (`src/devtools/protocol/`, by `tools/devtools_protocol_gen.zig`) carry their descriptions; `GET /json/protocol` serves the definitions.

- curl (the curl license, MIT-style: `COPYING` in its tree), pinned in `build.zig.zon` as Crane's fork, https://github.com/zig-whatwg/curl branch `crane/8.18.0-boringssl1-net2-h2` at `61f0347745309932face8da70290317158215df5`: curl 8.18.0 (tag `curl-8_18_0`) plus five commits - the Zig packaging of allyourcodebase/curl at `5184bb9ff29cb0878be7983734c6852602570ea5` (MIT License (Expat), Copyright (c) contributors; text in the fork's `zig/LICENSE-allyourcodebase-curl`), a CONNECT_ONLY connection left without curl's HTTP/2 filter, `CURLOPT_HTTP_LENIENT`, `CURLOPT_SSL_FUNCTION` (a per-connection SSL callback), and the HTTP/2 connection and stream priority options (`CURLOPT_HTTP2_SETTINGS`, `CURLOPT_HTTP2_CONNECTION_WINDOW`, `CURLOPT_HTTP2_PSEUDO_HEADER_ORDER`, `CURLOPT_STREAM_URGENCY`, `CURLOPT_HTTP1_CONNECTION_IN_PLACE`). The four curl changes are Crane's own code, drafted for upstream curl; the last reproduces the algorithm of Chromium's `net/spdy/http2_priority_dependencies.cc` (BSD-3-Clause, Copyright 2016 The Chromium Authors), not its code.

- nghttp2 (MIT License: `COPYING` in its tree, Copyright (c) 2012, 2014, 2015, 2016 Tatsuhiro Tsujikawa and Copyright (c) 2012, 2014, 2015, 2016 nghttp2 contributors), pinned in `build.zig.zon` as Crane's fork, https://github.com/zig-whatwg/nghttp2 branch `crane/1.70.0` at `c62429a6f83c576c5ff46d31ec69dea6ecb7d214`: nghttp2 1.70.0 (tag `v1.70.0`, commit `85e300c79`) plus two commits - `nghttp2_option_set_send_rfc7540_priorities()` (a client's request HEADERS frame carries its RFC 7540 priority fields again, send-only) and the HPACK decoder's limit raised when a larger SETTINGS_HEADER_TABLE_SIZE is submitted rather than at its ACK - both Crane's own code, written for upstream nghttp2. Only its `lib/` is compiled into Crane (`src/platform/kit/curl/curl_build.zig`, `buildNghttp2`), as HTTP/2 for libcurl and for the WebSocket transport's own HTTP/2 session.

- Mbed TLS 3.6.8 (Apache-2.0 OR GPL-2.0-or-later; Crane takes it under Apache-2.0: `LICENSE` in its tree), pinned in `build.zig.zon` as the upstream tag `mbedtls-3.6.8` (https://github.com/Mbed-TLS/mbedtls, commit `82e69999f91126589a28b70dd75b69fbcabe2711`) and compiled into Crane by `src/platform/kit/curl/curl_build.zig` (`buildMbedtls`), whose recipe is that of the allyourcodebase/mbedtls Zig package (MIT License (Expat), Copyright (c) contributors) Crane pinned until 3.6.6: WebCrypto's PSA, RSA and NIST key wrap, kit/posix's TLS server and the tests' TLS servers (and TLS for libcurl until queue 276, which moved the network to BoringSSL). Crane compiled a modified copy of its `library/x509_crt.c` from 2026-12-05 (GitHub #135, upstream issue https://github.com/Mbed-TLS/mbedtls/issues/11121) until queue 276 retired it: upstream's files are compiled unmodified.

- BoringSSL (Apache-2.0: `LICENSE` in its tree, which at this revision is the Apache License 2.0 alone; no `NOTICE` file), pinned in `build.zig.zon` at commit `5b83e5d1abf0ae0033ae52ab579d906b67633b2c` - the revision Chromium 157.0.8103.51's `DEPS` pins (`boringssl_revision`) - from https://boringssl.googlesource.com/boringssl (the archive that server makes of the commit, mirrored unmodified, byte for byte, as the release asset https://github.com/zig-whatwg/boringssl/releases/tag/source-5b83e5d1abf0, which the build fetches: GitHub #209), and compiled into Crane by `src/platform/kit/curl/boringssl_build.zig` from its own generated source lists (`gen/sources.json`): libcrypto, libssl and libpki, the network's TLS library (queue 276). Every file of those targets was read for its licence header on 2026-12-06: 615 carry the Apache License 2.0 header (Copyright The BoringSSL Authors, Google Inc. and others; `crypto/chacha/chacha.cc` and `crypto/curve25519/curve25519.cc` say parts derive from public-domain code by D. J. Bernstein and from SUPERCOP's ref10), the 137 generated assembly files come from Perl scripts that carry it (`vpaes-armv7.pl` and `vpaes-armv8.pl` note Mike Hamburg's public-domain original), `crypto/poly1305/poly1305_arm_asm.S` is public domain (SUPERCOP's neon2, by D. J. Bernstein and Peter Schwabe), and those with no header - three FIPS known-answer data files, `crypto/armv8_feature_parsing.h`, `include/openssl/pki/verify.h` - are under the project's `LICENSE`. Its `third_party/fiat` files are fiat-crypto's (https://github.com/mit-plv/fiat-crypto at `6ccc6638716d4632304baf1adbb5c47c3a12ea6f`, Apache-2.0, Copyright 2015-2020 the fiat-crypto authors: `third_party/fiat/LICENSE` and `AUTHORS` in BoringSSL's tree). Crane copies none of its code into its own files.

- SQLite 3.54.1 (public domain: https://www.sqlite.org/copyright.html - "Anyone is free to copy, modify, publish, use, compile, sell, or distribute the original SQLite code, either in source code form or as a compiled binary, for any purpose, commercial or non-commercial, and by any means"), compiled into Crane from sqlite.org's amalgamation, pinned in `build.zig.zon` as `https://www.sqlite.org/2026/sqlite-autoconf-3540100.tar.gz` (SHA3-256 `b6ced585c750916b1052667239a12c25a7ff34e7f06e1e6e01ecb0427657d9c4`, the one sqlite.org publishes), built by `src/platform/kit/sqlite/sqlite_build.zig`.

## License texts

### A. BSD-2-Clause (Apple), as it appears in the Blink editing files

```
Copyright (C) 2004, 2005, 2006, 2007, 2008, 2009 Apple Inc. All rights
reserved.

Copyright (C) 2004, 2005, 2006, 2007 Apple Inc. All rights reserved.

Redistribution and use in source and binary forms, with or without
modification, are permitted provided that the following conditions
are met:
1. Redistributions of source code must retain the above copyright
   notice, this list of conditions and the following disclaimer.
2. Redistributions in binary form must reproduce the above copyright
   notice, this list of conditions and the following disclaimer in the
   documentation and/or other materials provided with the distribution.

THIS SOFTWARE IS PROVIDED BY APPLE COMPUTER, INC. ``AS IS'' AND ANY
EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE
IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR
PURPOSE ARE DISCLAIMED.  IN NO EVENT SHALL APPLE COMPUTER, INC. OR
CONTRIBUTORS BE LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL,
EXEMPLARY, OR CONSEQUENTIAL DAMAGES (INCLUDING, BUT NOT LIMITED TO,
PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES; LOSS OF USE, DATA, OR
PROFITS; OR BUSINESS INTERRUPTION) HOWEVER CAUSED AND ON ANY THEORY
OF LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT
(INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE
OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.
```

### B. BSD-3-Clause (Google), as it appears in `number_input_type.cc`

```
Copyright (C) 2010 Google Inc. All rights reserved.
Copyright (C) 2011 Apple Inc. All rights reserved.

Redistribution and use in source and binary forms, with or without
modification, are permitted provided that the following conditions are
met:

    * Redistributions of source code must retain the above copyright
notice, this list of conditions and the following disclaimer.
    * Redistributions in binary form must reproduce the above
copyright notice, this list of conditions and the following disclaimer
in the documentation and/or other materials provided with the
distribution.
    * Neither the name of Google Inc. nor the names of its
contributors may be used to endorse or promote products derived from
this software without specific prior written permission.

THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS
"AS IS" AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT
LIMITED TO, THE IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR
A PARTICULAR PURPOSE ARE DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT
OWNER OR CONTRIBUTORS BE LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL,
SPECIAL, EXEMPLARY, OR CONSEQUENTIAL DAMAGES (INCLUDING, BUT NOT
LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES; LOSS OF USE,
DATA, OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER CAUSED AND ON ANY
THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT
(INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE
OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.
```

### C. BSD-3-Clause (The Chromium Authors), Chromium's `LICENSE`

```
Copyright 2015 The Chromium Authors

Redistribution and use in source and binary forms, with or without
modification, are permitted provided that the following conditions are
met:

   * Redistributions of source code must retain the above copyright
notice, this list of conditions and the following disclaimer.
   * Redistributions in binary form must reproduce the above
copyright notice, this list of conditions and the following disclaimer
in the documentation and/or other materials provided with the
distribution.
   * Neither the name of Google LLC nor the names of its
contributors may be used to endorse or promote products derived from
this software without specific prior written permission.

THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS
"AS IS" AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT
LIMITED TO, THE IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR
A PARTICULAR PURPOSE ARE DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT
OWNER OR CONTRIBUTORS BE LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL,
SPECIAL, EXEMPLARY, OR CONSEQUENTIAL DAMAGES (INCLUDING, BUT NOT
LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES; LOSS OF USE,
DATA, OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER CAUSED AND ON ANY
THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT
(INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE
OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.
```

### D. BSD-3-Clause (web-platform-tests), WPT's `LICENSE.md`

```
Copyright © web-platform-tests contributors

Redistribution and use in source and binary forms, with or without modification, are permitted provided that the following conditions are met:

1. Redistributions of source code must retain the above copyright notice, this list of conditions and the following disclaimer.
2. Redistributions in binary form must reproduce the above copyright notice, this list of conditions and the following disclaimer in the documentation and/or other materials provided with the distribution.
3. Neither the name of the copyright holder nor the names of its contributors may be used to endorse or promote products derived from this software without specific prior written permission.

THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS" AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE ARE DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT HOLDER OR CONTRIBUTORS BE LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.
```

### E. BSD-3-Clause (the V8 project authors), V8's `LICENSE` (the part for V8's own code)

```
Copyright 2014, the V8 project authors. All rights reserved.
Redistribution and use in source and binary forms, with or without
modification, are permitted provided that the following conditions are
met:

    * Redistributions of source code must retain the above copyright
      notice, this list of conditions and the following disclaimer.
    * Redistributions in binary form must reproduce the above
      copyright notice, this list of conditions and the following
      disclaimer in the documentation and/or other materials provided
      with the distribution.
    * Neither the name of Google Inc. nor the names of its
      contributors may be used to endorse or promote products derived
      from this software without specific prior written permission.

THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS
"AS IS" AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT
LIMITED TO, THE IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR
A PARTICULAR PURPOSE ARE DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT
OWNER OR CONTRIBUTORS BE LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL,
SPECIAL, EXEMPLARY, OR CONSEQUENTIAL DAMAGES (INCLUDING, BUT NOT
LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES; LOSS OF USE,
DATA, OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER CAUSED AND ON ANY
THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT
(INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE
OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.
```

### F. MIT (ajv), ajv's `LICENSE`

```
The MIT License (MIT)

Copyright (c) 2015-2017 Evgeny Poberezkin

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```
