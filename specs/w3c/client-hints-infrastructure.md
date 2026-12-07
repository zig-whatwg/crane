## 1. Introduction

Client Hints is collection of HTTP and user-agent features that enables
privacy-preserving, proactive content negotiation with an explicit
third-party delegation mechanism:

- Proactive content negotiation at the HTTP layer enables servers to
 request delivery of specific hints, in order to enable optimized and
 automated selection of resources based on a user's device, conditions
 and preferences, and lets clients decide which hint requests they want
 to grant, with per-hint and per-origin granularity.

- Integration of said mechanism with web concepts, defined in this
 document, enables browsers to benefit from content adaptation, and
 have it play nicely with current web restrictions (e.g. same-origin
 policy).

- The opt-in nature of the mechanism enables browsers to advertise
 requested hint data (e.g. user agent and device characteristics)
 selectively to secure-transport origins, instead of appending such
 data on every outgoing request.

- Origin opt-in applies to same-origin assets only and delivery to
 third-party origins is subject to explicit first party delegation via
 Permissions Policy, enabling tight control over which third party
 origins can access requested hint data.

The goal of Client Hints is to **reduce passive fingerprinting** on the
web while **enabling scalable and privacy preserving content
adaptation** between client and server, via a standardized set of
content negotiation primitives at the HTTP and user agent levels.

## 2. Infrastructure definition

The specification of the Client Hints **infrastructure** is divided
between the following specifications and proposals:

- IETF
 [\[RFC8942\]](#biblio-rfc8942 "HTTP Client Hints")

 - Provides the motivation for Client Hints.

 - Defines the `Accept-CH` response header, which servers may use to
 advertise support for certain Client Hints.

 - Provides both general guidelines, and formal requirements, about
 Client Hints' impact on caching, security, and privacy.

 - Does *not* define any actual, particular hints -- or say anything
 about how Client Hints works in web contexts.

- Client Hints infrastructure - this document

 - Defines how web clients should process the `Accept-CH` headers sent
 by servers.

 - Defines the environment settings object state related to
 `Accept-CH`, which stores information about which servers should get
 which hints.

 - Defines how, and when, web clients should actually go about sending
 hints, based on the state of their environment settings object.

 - More specifically, it integrates the HTML web concepts with
 Fetch's algorithms to make sure that opted-in hints are added to
 requests for same-origin or delegated-to cross-origin requests. It
 also makes sure hints are removed from not delegated-to
 cross-origin requests after redirections.

 - Defines the `Critical-CH` response header, which servers may use to
 request a restart to include critical Client Hints missing in the
 initial load.

 - Integrates those concepts with the
 [\[HTML\]](#biblio-html "HTML Standard") and
 [\[FETCH\]](#biblio-fetch "Fetch Standard")
 specifications, by patching various concepts there.

- [W3C Permissions Policy
 specification](#biblio-permissions-policy "Permissions Policy")

 - In order to perform third party Client Hint delegation, Permissions
 Policy has been extended to control features within fetch requests
 (rather than just Documents). See [Permissions Policy § 9.15 Should
 request be allowed to use
 feature?](https://w3c.github.io/webappsec-permissions-policy/#algo-should-request-be-allowed-to-use-feature)

- [Client Hints
 Reliability](#biblio-client-hint-reliability "Client Hint Reliability")

 - See [Interaction with `ACCEPT_CH`
 frame](#interaction-with-accept-ch-frame).

## 3. Environment settings object processing

### 3.1. Client hints set

A [client hints set] is a
[set](https://infra.spec.whatwg.org/#ordered-set) of [client hints
token](#client-hints-token)s.

### 3.2. `Accept-CH` cache

An [Accept-CH cache] is owned by the user agent and is an [ordered
map](https://infra.spec.whatwg.org/#ordered-map),
[keyed](https://infra.spec.whatwg.org/#map-key) on [origin] (an
[origin](https://url.spec.whatwg.org/#concept-url-origin)), with a value of [client hints
set] (a [client hints
set](#client-hints-set)).

The Accept-CH cache can effectively act as an alternative cookie store,
since sites can use each of the hints as a bit set on the client, and
that information will be communicated to them on every request. As such,
a user agent MUST evict that cache whenever the user clears their
cookies or when session cookies expire. A user agent also MUST clear the
Accept-CH according to the rules of the [Clear-Site-Data
Header](https://w3c.github.io/webappsec-clear-site-data/#header).

A site can clear the browser's `Accept-CH` cache for its origin by
sending an empty `Accept-CH` header in a response. This sets the
origin's [client hints
set](#client-hints-set) to
an empty set.

There MAY be multiple `Accept-CH` headers per-response and
[sf-lists](https://www.rfc-editor.org/rfc/rfc8941.html#name-lists) can be split across lines as long as each line contains
at least one token.

 As the cache can only be modified by the top-level
frame, it is considered to be partitioned.

When asked to [update the client hints set from
cache] given a `settingsObject`:

1. Let `hintSet` be an empty [ordered
 set](https://infra.spec.whatwg.org/#ordered-set).
2. Let `originMatchingEntries` be the entries in the
 [Accept-CH cache](#accept-ch-cache) whose
 [origin](#accept-ch-cache-origin) is [same
 origin](https://html.spec.whatwg.org/multipage/browsers.html#same-origin) with `settingsObject`'s
 [origin](https://html.spec.whatwg.org/multipage/webappapis.html#concept-settings-object-origin).
3. For each `entry` in `originMatchingEntries`,
 for each `token` in `entry`'s [client hints
 set](#accept-ch-cache-client-hints-set),
 [append](https://infra.spec.whatwg.org/#set-append) the `token` to `hintSet`.
4. Let `frameHintSet` be the [ordered
 set](https://infra.spec.whatwg.org/#ordered-set) of hints requested by the `ACCEPT_CH` Frame (if
 any).
5. For each `hint` in `frameHintSet`
 [append](https://infra.spec.whatwg.org/#set-append) the `hint` to `hintSet`.
6. For each `hint` in `hintSet`,
 [append](https://infra.spec.whatwg.org/#set-append) `hint` to `settingsObject`'s
 [client hints
 set](#environment-settings-object-client-hints-set).

When asked to [create or override the cached client hints
set] given a
`settingsObject` and `response`:

1. If `settingsObject` is a [non-secure
 context](https://html.spec.whatwg.org/multipage/webappapis.html#non-secure-context), abort these steps.
2. Let `browsingContext` be `settingsObject`'s
 [global
 object](https://html.spec.whatwg.org/multipage/webappapis.html#concept-settings-object-global)'s [browsing
 context](https://html.spec.whatwg.org/multipage/nav-history-apis.html#window-bc).
3. If the [top-level browsing
 context](https://html.spec.whatwg.org/multipage/document-sequences.html#top-level-browsing-context) does not equal `browsingContext`, abort
 these steps.
4. If `response`'s `Accept-CH` header is not present, abort
 these steps.
5. Let `hintSet` be an empty [ordered
 set](https://infra.spec.whatwg.org/#ordered-set).
6. For each `hint` in the result of parsing `Accept-CH`
 according to the header parsing rules, as a
 [field-name](#field-name):
 1. If `hint` is a [client hints
 token](#client-hints-token) add it to `hintSet`.
7. Let `origin` be `response`'s
 [origin](https://url.spec.whatwg.org/#concept-url-origin).
8. [Set](https://infra.spec.whatwg.org/#map-set) [Accept-CH
 cache](#accept-ch-cache)\[`origin`\] to `hintSet`.

### 3.3. `Critical-CH`

If an
[origin](https://url.spec.whatwg.org/#concept-url-origin) is loaded and the server sets an `Accept-CH` header
that lists hints not already in the current [Accept-CH
cache](#accept-ch-cache) that
means only subsiquent loads of that
[origin](https://url.spec.whatwg.org/#concept-url-origin) will include the hints. If it's critical that every
load (including the first) has the requested Client Hints, then the
server can set a `Critical-CH` header to request a restart. The
`Critical-CH` header itself does not modify the [Accept-CH
cache](#accept-ch-cache).

A restart will only occur when a hint in the `Accept-CH` header is both
*not in* the [Accept-CH
cache](#accept-ch-cache) and
*in* the `Critical-CH` header. If hints listed in the `Critical-CH`
header are already in the [Accept-CH
cache](#accept-ch-cache) no
restart is needed as they were sent. If hints listed in the
`Critical-CH` header are not in the `Accept-CH` header a restart would
not result in the hints being included anyway.

The restart retries the entire navigation (including any prior
redirects).

There MAY be multiple `Critical-CH` headers per-response and
[sf-lists](https://www.rfc-editor.org/rfc/rfc8941.html#name-lists) can be split across lines as long as each line contains
at least one token.

When asked if the user agent [should restart loading the page for
critical client
hints] given a
`settingsObject` and `response`:

1. If `settingsObject` is a [non-secure
 context](https://html.spec.whatwg.org/multipage/webappapis.html#non-secure-context), abort these steps.
2. Let `browsingContext` be `settingsObject`'s
 [global
 object](https://html.spec.whatwg.org/multipage/webappapis.html#concept-settings-object-global)'s [browsing
 context](https://html.spec.whatwg.org/multipage/nav-history-apis.html#window-bc).
3. If the [top-level browsing
 context](https://html.spec.whatwg.org/multipage/document-sequences.html#top-level-browsing-context) does not equal `browsingContext`, abort
 these steps.
4. If `response`'s `Accept-CH` header is not present, abort
 these steps.
5. If `response`'s `Critical-CH` header is not present,
 abort these steps.
6. Let `missingHintSet` be an empty [ordered
 set](https://infra.spec.whatwg.org/#ordered-set).
7. For each `hint` in the result of parsing `Accept-CH`
 according to the header parsing rules, as a
 [field-name](#field-name):
 1. If `hint` is a [client hints
 token](#client-hints-token) add it to `missingHintSet`.
8. Let `origin` be `response`'s
 [origin](https://url.spec.whatwg.org/#concept-url-origin).
9. For each `hint` in [Accept-CH
 cache](#accept-ch-cache)\[`origin`\]:
 1. Remove `hint` from `missingHintSet` if
 present.
10. For each `hint` in the result of parsing `Critical-CH`
 according to the header parsing rules, as a
 [field-name](#field-name):
 1. If `hint` is in `missingHintSet` return
 `true`.
11. Return `false`.

### [3.4. ][[`Delegate-CH`]]
There MAY be multiple `Delegate-CH` tags per-document and this algorithm
is run once for each in the order of the appearance of the tags.

 This metadata *appends* [client hints
token](#client-hints-token)s to the [environment settings
object](https://html.spec.whatwg.org/multipage/webappapis.html#environment-settings-object)'s [client hints
set](#environment-settings-object-client-hints-set). It *does not* add those hints to the [Accept-CH
cache](#accept-ch-cache).

1. Let `metaElement` be the
 [`meta`](https://html.spec.whatwg.org/multipage/semantics.html#meta) element.
2. If any
 [`link`](https://html.spec.whatwg.org/multipage/semantics.html#the-link-element),
 [`style`](https://html.spec.whatwg.org/multipage/semantics.html#the-style-element), or
 [`script`](https://html.spec.whatwg.org/multipage/scripting.html#script) elements have begun to execute, then return.
3. If `metaElement` has no
 [`http-equiv`](https://html.spec.whatwg.org/multipage/semantics.html#attr-meta-http-equiv) attribute, or if that attribute's value is
 not `delegate-ch`, then return.
4. If `metaElement` has no
 [`content`](https://html.spec.whatwg.org/multipage/semantics.html#attr-meta-content) attribute, or if that attribute's value is
 the empty string, then return.
5. Let `settingsObject` be `metaElement`'s
 [relevant settings
 object](https://html.spec.whatwg.org/multipage/webappapis.html#relevant-settings-object).
6. If `settingsObject` is a [non-secure
 context](https://html.spec.whatwg.org/multipage/webappapis.html#non-secure-context), abort these steps.
7. Let `browsingContext` be `settingsObject`'s
 [global
 object](https://html.spec.whatwg.org/multipage/webappapis.html#concept-settings-object-global)'s [browsing
 context](https://html.spec.whatwg.org/multipage/nav-history-apis.html#window-bc).
8. If the [top-level browsing
 context](https://html.spec.whatwg.org/multipage/document-sequences.html#top-level-browsing-context) does not equal `browsingContext`, abort
 these steps.
9. Let `permissionsPolicy` be `metaElement`'s
 node document's [permissions
 policy](https://html.spec.whatwg.org/multipage/dom.html#concept-document-permissions-policy).
10. Let `delegateCHValue` be the value of
 `metaElement`'s
 [`content`](https://html.spec.whatwg.org/multipage/semantics.html#attr-meta-content) attribute.
11. Let `policyDirective` be the result of running
 [Permissions Policy § 9.3 Parse policy
 directive](https://w3c.github.io/webappsec-permissions-policy/#algo-parse-policy-directive)
 on `delegateCHValue` and the
 [origin](https://url.spec.whatwg.org/#concept-url-origin) of the `metaElement`'s node document.
12. For each `feature`-\>`allowList` of
 `policyDirective`:
 1. If `feature` is not a [client hints
 token](#client-hints-token), then continue.
 2. If `permissionsPolicy`\[`feature`\]\'s
 [permissions
 policy](#biblio-permissions-policy "Permissions Policy")
 is `*`, then continue.
 3. Let `filteredAllowList` be an empty [ordered
 set](https://infra.spec.whatwg.org/#ordered-set).
 4. For each `item` in `allowList`:
 1. If `item` is
 [origin](https://url.spec.whatwg.org/#concept-url-origin) then
 [Append](https://infra.spec.whatwg.org/#set-append) `item` to
 `filteredAllowList`.
 5. [Append](https://infra.spec.whatwg.org/#set-append) `feature` to
 `settingsObject`'s [client hints
 set](#environment-settings-object-client-hints-set) and
 [Append](https://infra.spec.whatwg.org/#set-append) `filteredAllowList` to
 `permissionsPolicy`\[`feature`\]\'s
 [permissions
 policy](#biblio-permissions-policy "Permissions Policy").

Clarify detection of
[`link`](https://html.spec.whatwg.org/multipage/semantics.html#the-link-element),
[`style`](https://html.spec.whatwg.org/multipage/semantics.html#the-style-element), or
[`script`](https://html.spec.whatwg.org/multipage/scripting.html#script) element execution. [\[Issue
#110\]](https://github.com/WICG/client-hints-infrastructure/issues/110)

### 3.5. Interaction with `ACCEPT_CH` frame

The `ACCEPT_CH` frame is a way for Client Hints to be requested by a
server during the TLS handshake of HTTP/2 and HTTP/3. The requested
hints are *not* persisted in the [Accept-CH
cache](#accept-ch-cache), but
will be retrieved and merged when [update the client hints set from
cache](#update-the-client-hints-set-from-cache) is run. The full processing model is defined in [Client
Hints
Reliability](#biblio-client-hint-reliability "Client Hint Reliability").

There MUST be only one `ACCEPT_CH` frames per-connection. Additional
frames will be ignored.

## 4. Integration with HTML

This specification integrates with the
[\[HTML\]](#biblio-html "HTML Standard")
specification by patching the algorithms below:

### 4.1. Navigable

Add a new field to
[navigable](https://html.spec.whatwg.org/multipage/browsing-the-web.html#changing-nav-continuation-navigable):

- A [`Critical-CH` restart time]
 [`DOMHighResTimeStamp`](https://w3c.github.io/hr-time/#typedefdef-domhighrestimestamp), initially 0. This records the time the navigation
 was restarted to ensure required Client Hint headers will be sent.

### 4.2. Navigation response

At [populating a session history
entry](https://html.spec.whatwg.org/multipage/browsing-the-web.html#populating-a-session-history-entry), in step 6 after substep 7 insert the following:

1. Let `shouldRestartForCriticalClientHints` be `false`.
2. If `navigable`'s [Critical-CH restart
 time](#critical-ch-restart-time) is 0:
 1. Let `shouldRestartForCriticalClientHints` be the
 result of running [should restart page for critical client
 hints] with the [relevant settings
 object](https://html.spec.whatwg.org/multipage/webappapis.html#relevant-settings-object) and `response`.
3. Run [create or override the cached client hints
 set](#abstract-opdef-create-or-override-the-cached-client-hints-set) with the [relevant settings
 object](https://html.spec.whatwg.org/multipage/webappapis.html#relevant-settings-object) and `response` as inputs.
4. If `shouldRestartForCriticalClientHints` then:
 1. Set `navigable`'s [Critical-CH restart
 time](#critical-ch-restart-time) to the [current high resolution
 time](https://w3c.github.io/hr-time/#dfn-current-high-resolution-time).
 2. Restart the initial navigation (before any redirects).
5. If `navigable`'s [Critical-CH restart
 time](#critical-ch-restart-time) is not 0:
 1. Set `navigationParams`'s [Critical-CH restart
 time](#critical-ch-restart-time) to be `navigable`'s [Critical-CH
 restart
 time](#critical-ch-restart-time).

Clarify how \"Restart the initial
navigation (before any redirects)\" integrates with the HTML spec.
[\[Issue
#154\]](https://github.com/WICG/client-hints-infrastructure/issues/154)

At [navigation params], append the following:

`Critical-CH` restart time
: a
 [`DOMHighResTimeStamp`](https://w3c.github.io/hr-time/#typedefdef-domhighrestimestamp) used for [creating the navigation timing
 entry](https://w3c.github.io/navigation-timing/#create-the-navigation-timing-entry) for the new `Document`. This records the time the
 navigation was restarted to ensure required Client Hint headers will
 be sent.

### 4.3. Service Worker initialization

At [set up a worker environment settings
object](https://html.spec.whatwg.org/multipage/workers.html#set-up-a-worker-environment-settings-object), after step 6, add the following step:

1. If `worker global scope` implements
 [`ServiceWorkerGlobalScope`](https://w3c.github.io/ServiceWorker/#serviceworkerglobalscope), then set `settings object`'s [client
 hints
 set](#environment-settings-object-client-hints-set) to be a
 [clone](https://infra.spec.whatwg.org/#list-clone) of `outside settings`' [client hints
 set](#environment-settings-object-client-hints-set).

### 4.4. Standard metadata names

For the section [standard metadata
names](https://html.spec.whatwg.org/multipage/semantics.html#standard-metadata-names), add a subsection named `delegate-ch` with the
[outlined explanation](#delegate-ch).

### 4.5. Extending environment settings object

An [environment settings
object](https://html.spec.whatwg.org/multipage/webappapis.html#environment-settings-object) has a [client hints
set]: a
[client hints set](#client-hints-set), initially the empty set, used for
[fetches](https://fetch.spec.whatwg.org/#concept-fetch) performed using the [environment settings
object](https://html.spec.whatwg.org/multipage/webappapis.html#environment-settings-object) as a
[request](https://fetch.spec.whatwg.org/#concept-request-request)
[client](https://fetch.spec.whatwg.org/#concept-request-client).

## 5. Request processing

When asked to [append client hints to
request] with
`settingsObject` and `request` as input, run the
following steps:

1. If `request` is a [non-subresource
 request](https://fetch.spec.whatwg.org/#non-subresource-request) for a \"sharedworker\" or \"worker\"
 [destination](https://fetch.spec.whatwg.org/#concept-request-destination), exit without appending any hints to the [header
 list](https://fetch.spec.whatwg.org/#concept-request-header-list).
2. Let `hintSet` be an empty [client hints
 set](#client-hints-set).
3. Run [update the client hints set from
 cache](#update-the-client-hints-set-from-cache) with `settingsObject`.
4. For each [client hints
 token](#client-hints-token) `lowEntropyHint` in the registry's [low
 entropy hint
 table](#low-entropy-hint-table),
 [append](https://infra.spec.whatwg.org/#set-append) `lowEntropyHint` to
 `hintSet`.
5. If `request`'s
 [client](https://fetch.spec.whatwg.org/#concept-request-client) is not null, then for each [client hints
 token](#client-hints-token) `requestHint` in
 `settingsObject`'s [client hints
 set](#environment-settings-object-client-hints-set),
 [append](https://infra.spec.whatwg.org/#set-append) `requestHint` to `hintSet`.
6. For each `hintName` in `hintSet`:
 1. If `request` is not a [navigation
 request](https://fetch.spec.whatwg.org/#navigation-request) for a \"document\"
 [destination](https://fetch.spec.whatwg.org/#concept-request-destination):
 1. Let `requestPermitsHint` be the result of running
 [Permissions Policy § 9.15 Should request be allowed to use
 feature?](https://w3c.github.io/webappsec-permissions-policy/#algo-should-request-be-allowed-to-use-feature)
 given `request` and `hintName`'s
 associated feature in [§ 7.2 Policy-controlled
 features](#policy-controlled-features).
 2. If `requestPermitsHint` is `false`, then continue
 to next `hintName`.
 2. If the user agent decides, in an
 [implementation-defined](https://infra.spec.whatwg.org/#implementation-defined) way (see [§ 8 Security and Privacy
 considerations](#privacy)), to omit this hint then continue.
 3. Let `value` be the result of running [find client
 hint
 value](#find-client-hint-value) with `hintName`.
 4. If the user agent decides, in an
 [implementation-defined](https://infra.spec.whatwg.org/#implementation-defined) way (see [§ 8 Security and Privacy
 considerations](#privacy)), to modify `value` then do
 so.
 5. [append](https://fetch.spec.whatwg.org/#concept-header-list-append) `hintName`/`value` to the
 [header
 list](https://fetch.spec.whatwg.org/#concept-request-header-list).

When asked to [remove client hints from redirect if
needed] with `request`
as input, run the following steps:

1. [For
 each](https://infra.spec.whatwg.org/#list-iterate) `hintToken` in the list of [client hints
 token](#client-hints-token)s:

 1. If `request`'s [header
 list](https://fetch.spec.whatwg.org/#concept-request-header-list)
 [contains](https://fetch.spec.whatwg.org/#header-list-contains) `hintToken`, then remove
 `hintToken` from `request`'s [header
 list](https://fetch.spec.whatwg.org/#concept-request-header-list).

## 6. Integration with Fetch

This specification integrates with the
[\[FETCH\]](#biblio-fetch "Fetch Standard")
specification by patching the algorithms below:

In [HTTP-network-or-cache
fetch](https://fetch.spec.whatwg.org/#concept-http-network-or-cache-fetch), within step 8, after substep 23, run [append client
hints to
request](#abstract-opdef-append-client-hints-to-request) with the [relevant settings
object](https://html.spec.whatwg.org/multipage/webappapis.html#relevant-settings-object) and `request` as input.

In [HTTP-redirect
fetch](https://fetch.spec.whatwg.org/#concept-http-redirect-fetch), after step 11, run [remove client hints from redirect
if
needed](#abstract-opdef-remove-client-hints-from-redirect-if-needed) with `request` as input.

In [forbidden
request-header](https://fetch.spec.whatwg.org/#forbidden-request-header), to the list of headers within step 1, add `Save-Data`,
`DPR`, `Device-Memory`, `Width`, and `Viewport-Width`.

## 7. Feature Registry

 This section contains feature-specific definitions. New
features that rely on the Client Hints infrastructure need to add their
respective definitions to this registry. User Agents can implement some
of those features without implementing others.

### 7.1. Client hints token

A [client hints token] is a
[byte-lowercase](https://infra.spec.whatwg.org/#byte-lowercase) representation of one of `Save-Data`, `Sec-CH-DPR`,
`Sec-CH-Width`, `Sec-CH-Viewport-Width`, `Sec-CH-Viewport-Height`,
`Sec-CH-Device-Memory`, `Sec-CH-RTT`, `Sec-CH-Downlink`, `Sec-CH-ECT`,
`Sec-CH-Prefers-Color-Scheme`, `Sec-CH-Prefers-Reduced-Motion`,
`Sec-CH-UA`, `Sec-CH-UA-Arch`, `Sec-CH-UA-Bitness`,
`Sec-CH-UA-Full-Version`, `Sec-CH-UA-Full-Version-List`,
`Sec-CH-UA-Mobile`, `Sec-CH-UA-Model`, `Sec-CH-UA-Platform`,
`Sec-CH-UA-Platform-Version`, or `Sec-CH-UA-WoW64`.

 A client hints token will also match the request header
sent by the user agent when appropriate (as determined by the [request
processing algorithm](#request-processing)).

### 7.2. Policy-controlled features

This document defines [policy-controlled client hints
features], the following [policy-controlled
features](https://w3c.github.io/webappsec-permissions-policy/#policy-controlled-feature):

- [`ch-save-data`] which has a [default
 allowlist](https://w3c.github.io/webappsec-permissions-policy/#policy-controlled-feature-default-allowlist) of `'*'`

- [`ch-dpr`] which
 has a [default
 allowlist](https://w3c.github.io/webappsec-permissions-policy/#policy-controlled-feature-default-allowlist) of `'self'`

- [`ch-width`]
 which has a [default
 allowlist](https://w3c.github.io/webappsec-permissions-policy/#policy-controlled-feature-default-allowlist) of `'self'`

- [`ch-viewport-width`] which has a [default
 allowlist](https://w3c.github.io/webappsec-permissions-policy/#policy-controlled-feature-default-allowlist) of `'self'`

- [`ch-viewport-height`] which has a [default
 allowlist](https://w3c.github.io/webappsec-permissions-policy/#policy-controlled-feature-default-allowlist) of `'self'`

- [`ch-device-memory`] which has a [default
 allowlist](https://w3c.github.io/webappsec-permissions-policy/#policy-controlled-feature-default-allowlist) of `'self'`

- [`ch-rtt`] which
 has a [default
 allowlist](https://w3c.github.io/webappsec-permissions-policy/#policy-controlled-feature-default-allowlist) of `'self'`

- [`ch-downlink`] which has a [default
 allowlist](https://w3c.github.io/webappsec-permissions-policy/#policy-controlled-feature-default-allowlist) of `'self'`

- [`ch-ect`] which
 has a [default
 allowlist](https://w3c.github.io/webappsec-permissions-policy/#policy-controlled-feature-default-allowlist) of `'self'`

- [`ch-prefers-color-scheme`] which has a [default
 allowlist](https://w3c.github.io/webappsec-permissions-policy/#policy-controlled-feature-default-allowlist) of `'self'`

- [`ch-prefers-reduced-motion`] which has a [default
 allowlist](https://w3c.github.io/webappsec-permissions-policy/#policy-controlled-feature-default-allowlist) of `'self'`

- [`ch-ua`] which has
 a [default
 allowlist](https://w3c.github.io/webappsec-permissions-policy/#policy-controlled-feature-default-allowlist) of `'*'`

- [`ch-ua-arch`]
 which has a [default
 allowlist](https://w3c.github.io/webappsec-permissions-policy/#policy-controlled-feature-default-allowlist) of `'self'`

- [`ch-ua-bitness`] which has a [default
 allowlist](https://w3c.github.io/webappsec-permissions-policy/#policy-controlled-feature-default-allowlist) of `'self'`

- [`ch-ua-form-factors`] which has a [default
 allowlist](https://w3c.github.io/webappsec-permissions-policy/#policy-controlled-feature-default-allowlist) of `'self'`

- [`ch-ua-full-version`] which has a [default
 allowlist](https://w3c.github.io/webappsec-permissions-policy/#policy-controlled-feature-default-allowlist) of `'self'`

- [`ch-ua-full-version-list`] which has a [default
 allowlist](https://w3c.github.io/webappsec-permissions-policy/#policy-controlled-feature-default-allowlist) of `'self'`

- [`ch-ua-mobile`] which has a [default
 allowlist](https://w3c.github.io/webappsec-permissions-policy/#policy-controlled-feature-default-allowlist) of `'*'`

- [`ch-ua-model`] which has a [default
 allowlist](https://w3c.github.io/webappsec-permissions-policy/#policy-controlled-feature-default-allowlist) of `'self'`

- [`ch-ua-platform`] which has a [default
 allowlist](https://w3c.github.io/webappsec-permissions-policy/#policy-controlled-feature-default-allowlist) of `'*'`

- [`ch-ua-platform-version`] which has a [default
 allowlist](https://w3c.github.io/webappsec-permissions-policy/#policy-controlled-feature-default-allowlist) of `'self'`

- [`ch-ua-wow64`] which has a [default
 allowlist](https://w3c.github.io/webappsec-permissions-policy/#policy-controlled-feature-default-allowlist) of `'self'`

Should we tie low-entropy-ness to
allowlists, generally?

### 7.3. Low-entropy hint table

The [low-entropy hint table] below defines hints
that are safe to send by default due to their low amounts of entropy.

A [high-entropy client hint] is a client hint that is not in the
[low-entropy hint
table](#low-entropy-hint-table).

[Name](https://fetch.spec.whatwg.org/#concept-header-name)

[Value](https://fetch.spec.whatwg.org/#concept-header-value)

`Save-Data`

a suitable [Save-Data
value](https://wicg.github.io/savedata/#save-data-request-header-field)

`Sec-CH-UA`

a suitable [UA value](https://wicg.github.io/ua-client-hints/#sec-ch-ua)

`Sec-CH-UA-Mobile`

a suitable [Mobile
value](https://wicg.github.io/ua-client-hints/#sec-ch-ua-mobile)

`Sec-CH-UA-Platform`

a suitable [Platform
value](https://wicg.github.io/ua-client-hints/#sec-ch-ua-platform)

 If the value transmitted by `Save-Data` is the empty
string, the header will be omitted entirely. This is done to reduce
redundant header information sent by default.

### 7.4. Find client hint value

When asked to [find client hint value], given `hint` as
input, switch on `hint` and return the result:

`Save-Data`
: a suitable [Save-Data
 value](https://wicg.github.io/savedata/#save-data-request-header-field)

`DPR`
: a suitable [DPR
 value](https://wicg.github.io/responsive-image-client-hints/#sec-ch-dpr)

`Viewport-Width`
: a suitable [Viewport-Width
 value](https://wicg.github.io/responsive-image-client-hints/#sec-ch-viewport-width)

`Viewport-Height`
: a suitable [Viewport-Height
 value](https://wicg.github.io/responsive-image-client-hints/#sec-ch-viewport-height)

`Width`
: a suitable [Width
 value](https://wicg.github.io/responsive-image-client-hints/#sec-ch-width)

`Device-Memory`
: a suitable [Device-Memory
 value](https://www.w3.org/TR/device-memory/#sec-device-memory-client-hint-header)

`RTT`
: a suitable [RTT
 value](https://wicg.github.io/netinfo/#rtt-request-header-field)

`Downlink`
: a suitable [Downlink
 value](https://wicg.github.io/netinfo/#downlink-request-header-field)

`ECT`
: a suitable [ECT
 value](https://wicg.github.io/netinfo/#ect-request-header-field)

`Prefers-Color-Scheme`
: a suitable [color theme
 value](https://wicg.github.io/user-preference-media-features-headers/#sec-ch-prefers-color-scheme)

`Prefers-Reduced-Motion`
: a suitable [Reduced-Motion
 value](https://wicg.github.io/user-preference-media-features-headers/#sec-ch-prefers-reduced-motion)

`UA`
: a suitable [UA
 value](https://wicg.github.io/ua-client-hints/#sec-ch-ua)

`UA-Arch`
: a suitable [Arch
 value](https://wicg.github.io/ua-client-hints/#sec-ch-ua-arch)

`UA-Bitness`
: a suitable [Bitness
 value](https://wicg.github.io/ua-client-hints/#sec-ch-ua-bitness)

`UA-Full-Version`
: a suitable [Full-Version
 value](https://wicg.github.io/ua-client-hints/#sec-ch-ua-full-version)

`UA-Full-Version-List`
: a suitable [Full-Version-List
 value](https://wicg.github.io/ua-client-hints/#sec-ch-ua-full-version-list)

`UA-Mobile`
: a suitable [Mobile
 value](https://wicg.github.io/ua-client-hints/#sec-ch-ua-mobile)

`UA-Model`
: a suitable [Model
 value](https://wicg.github.io/ua-client-hints/#sec-ch-ua-model)

`UA-Platform`
: a suitable [Platform
 value](https://wicg.github.io/ua-client-hints/#sec-ch-ua-platform)

`UA-Platform-Version`
: a suitable [Platform-Version
 value](https://wicg.github.io/ua-client-hints/#sec-ch-ua-platform-version)

`UA-WoW64`
: a suitable [WoW64
 value](https://wicg.github.io/ua-client-hints/#sec-ch-ua-wow64)

Links for image features are broken,
need to actually define that and link to them.

## 8. Security and Privacy considerations

This specification exposes information regarding the user's preferences
and agent, which can be used as an active fingerprinting vector. [User
agents](https://infra.spec.whatwg.org/#user-agent) implementing this specification need to be aware of
that, and take that into consideration when deciding whether to
implement specific hints, modify their returned values for a given hint,
or omit the hint entirely.

For example, the user might have a site specific setting to override or
disable specific client hints to reduce the potential for
fingerprinting.

## 9. Terms

The following terms are defined in the HTTP specifications:
[field-name]
