## 1. Introduction

*This section is non-normative*.

Today, user agents generally identify themselves to servers by sending a
`User-Agent` HTTP request header field along with each request (defined
in Section 5.5.3 of
[\[rfc9110\]](#biblio-rfc9110 "HTTP Semantics")).
Ideally, this header would give servers the ability to perform content
negotiation, sending down exactly those bits that best represent the
requested resource in a given user agent, optimizing both bandwidth and
user experience. In practice, however, this header's value exposes far
more information about the user's device than seems appropriate as a
default, on the one hand, and intentionally obscures the true user agent
in order to bypass misguided server-side heuristics, on the other.

For example, a recent version of Chrome on iOS identifies itself as:

```
User-Agent: Mozilla/5.0 (iPhone; CPU iPhone OS 12_0 like Mac OS X)
 AppleWebKit/605.1.15 (KHTML, like Gecko)
 CriOS/69.0.3497.105 Mobile/15E148 Safari/605.1
```

While a recent version of Edge identifies itself as:

```
User-Agent: Mozilla/5.0 (Windows NT 10.0; Win64; x64)
 AppleWebKit/537.36 (KHTML, like Gecko) Chrome/68.0.2704.79
 Safari/537.36 Edge/18.014
```

There's quite a bit of information packed into those strings (along with
a fair number of lies). Version numbers, platform details, model
information, etc. are all broadcast along with every request, and form
the basis for fingerprinting schemes of all sorts. Individual vendors
have taken stabs at altering their user agent strings, and have run into
a few categories of feedback from developers that have stymied
historical approaches:

1. Brand and version information (e.g. \"Chrome 69\") allows websites
 to work around known bugs in specific releases that aren't otherwise
 detectable. For example, implementations of Content Security Policy
 have varied wildly between vendors, and it's difficult to know what
 policy to send in an HTTP response without knowing what browser is
 responsible for its parsing and execution.

2. Developers will often negotiate what content to send based on the
 user agent and platform. Some application frameworks, for instance,
 will style an application on iOS differently from the same
 application on Android in order to match each platform's aesthetic
 and design patterns.

3. Similarly to #1, OS revisions and architecture can be responsible
 for specific bugs which can be worked around in website's code, and
 narrowly useful for things like selecting appropriate executables
 for download (32 vs 64 bit, ARM vs Intel, etc).

4. Sophisticated developers use model/make to tailor their sites to the
 capabilities of the device (e.g.
 [\[FacebookYearClass\]](#biblio-facebookyearclass "Year class: A classification system for Android"))
 and to pinpoint performance bugs and regressions which sometimes are
 specific to model/make.

This document proposes a mechanism which might allow user agents to be a
bit more aggressive about removing entropy from the `User-Agent` string
generally by giving servers that really need some specific details about
the client the ability to opt-into receiving them. It introduces a
number of new Client Hints
([\[RFC8942\]](#biblio-rfc8942 "HTTP Client Hints"))
that can provide the client's branding and version information, the
underlying operating system's branding and major version, as well as
details about the underlying device. Rather than broadcasting this data
to everyone, all the time, user agents can make reasonable decisions
about how to respond to given sites\' requests for more granular data,
reducing the [passive
fingerprinting](https://w3c.github.io/fingerprinting-guidance/#dfn-passive-fingerprinting) surface area exposed to the network (see [Best Practice
1](https://w3c.github.io/fingerprinting-guidance/#avoid-passive-increases) in
[\[FINGERPRINTING-GUIDANCE\]](#biblio-fingerprinting-guidance "Mitigating Browser Fingerprinting in Web Specifications")).

### 1.1. Examples

*This section is non-normative*.

A user navigates to `https://example.com/` for the first time using the
latest version of the \"Examplary Browser\". Their user agent sends the
following headers along with the HTTP request:

```
Sec-CH-UA: "Examplary Browser"; v="73", ";Not?A.Brand"; v="27"
Sec-CH-UA-Mobile: ?0
Sec-CH-UA-Platform: "Windows"
```

The server is interested in rendering content consistent with the user's
underlying platform version, and asks for a little more information by
sending an `Accept-CH` header (Section 2.2.1 of
[\[RFC8942\]](#biblio-rfc8942 "HTTP Client Hints"))
along with the initial response:

```
Accept-CH: Sec-CH-UA-Platform-Version
```

In response, the user agent includes the platform version information in
the next request:

```
Sec-CH-UA: "Examplary Browser"; v="73", ";Not?A.Brand"; v="27"
Sec-CH-UA-Mobile: ?0
Sec-CH-UA-Platform: "Windows"
Sec-CH-UA-Platform-Version: "14.0.0"
```

### 1.2. Use Cases

*This section is non-normative*.

This section attempts to document the current uses for the `User-Agent`
string, and how similar functionality could be enabled using User-Agent
Client Hints (UA-CH).

#### 1.2.1. Differential serving

##### 1.2.1.1. Based on browser features

This use case enables services like [polyfill.io](https://polyfill.io)
to serve custom-tailored polyfills to their users, without bloating up
the experience of modern browser users.

Similarly, when serving Javascript to users, one can avoid transpilation
(which can result in bloat and inefficient code) for browsers that
support the latest ES features that were used. Finally, when serving
images, some browsers don't update their `Accept` request headers, while
in other cases the MIME type is not descriptive enough to distinguish
between different variants of the same format (e.g., WebP). In those
cases, knowing the browser and its version can be critical to serving
the right image variant.

For that use case to work, the server needs to be aware of the browser
and its meaningful version, and map that to a list of available
features. That enables it to know which polyfill or code variant to
serve.

Services that wish to do that using UA-CH will need to inspect the
`Sec-CH-UA` header, that is sent by default on every request, and modify
their response based on that.

##### 1.2.1.2. Browser bug workaround

Some browser versions have well-known bugs which require content to
workaround them. Triggering those bugs can result in browser crashes,
content breakage and other issues, and those bugs are by definition not
something that can be feature detected. Therefore, content needs to
avoid them altogether for affected browser versions.

For that use case, servers need to be aware of the browser and its
meaningful version, be aware of browser bugs that impact them, and apply
workarounds if the current browser version is impacted.

Services that wish to do that using UA-CH will need to inspect the
`Sec-CH-UA` header, sent by default on every request, and use it to
modify their response.

#### 1.2.2. Market Share Analytics

A browser's market share can be extremely important. Having visibility
into a browser's usage can encourage developers to test in that
particular browser, ensuring fewer compatibility issues for its users.
On top of that, a browser's market share can have a direct impact on the
browser vendors\' business goals, ensuring future development of the
browser.

For market share analytics to work, a server needs to be aware of one or
more of the following: user agent name and its meaningful version,
operating system and its version, and device model. It can then register
them and find their relative market shares.

Sites that wish to provide market share analytics using UA-CH will need
to inspect the `Sec-CH-UA` header, that is sent by default on every
request, and keep a record of it. Additional UA client hints may also be
requested depending on the use case (e.g., mobile device model
analytics).

By design, looking at individual entries in the brands list makes it
hard to distinguish between a less-popular browser's truthful brand name
and a more-popular browser's arbitrary GREASE. Since the less-popular
browser may include several popular brand names for compatibility
purposes, its users will likely be bucketed as using the more-popular
one if this approach is taken, leading to distorted views of usage share
that favour already-popular browsers and with less-popular browsers
possibly never gaining any visibility.

Hence, for analytics purposes, it is better to treat the brands list as
a unit, and compare it to known lists of brands sent by the various
(browser, version) pairs that are to be distinguished. This will
necessitate regular updates to the list of known lists of brands when
new browser versions are released or new browsers become popular, or
else everything will get bucketed as an unknown browser. However, as
this doesn't break sites for users, failing closed for unknown browsers
is acceptable in this context.

Such a list of known lists of brands could be maintained centrally and
used by many sites (as, e.g., browser feature support is maintained by
caniuse and MDN, and consumed by many webmasters).

The specification recommends that browsers fix the brands list they send
per version to make counting usage shares simpler (and also to help with
caching), so the known lists of brands can be a simple list mapping from
a set of brands to a (browser, version) pair.

#### 1.2.3. Content adaptation

Content adaptation is ensuring that users get content that's tailored to
their needs. There are [many dimensions to content
adaptation](https://blog.yoav.ws/adapting_without_assumptions/) beyond
the UA string: [viewport
dimensions](https://developers.google.com/web/fundamentals/performance/optimizing-content-efficiency/client-hints),
[device memory](https://w3c.github.io/device-memory/), [user
preferences](https://wicg.github.io/savedata/) and more. This
sub-section covers content adaptation needs that rely on information
that is part of the current `User-Agent` string.

##### 1.2.3.1. Browser based adaptation

Some sites choose to serve slightly different content to different
browsers. The reasons for that vary. Some reasons are legitimate (e.g.
wanting to serve different experiences to different browsers due to
their feature support). Other reasons are slightly less legitimate (e.g.
warning users that the site's developers haven't tested in their
browser). And then there are reasons which are outright wrong (e.g.
Willingness to block certain browsers\' users from accessing the site).

As browsers, we want to enable the former, while discouraging the
latter.

##### 1.2.3.2. Mobile specific site

Many site owners serve different content between mobile and desktop
sites. While responsive web design has made it possible to serve
multiple form factors using a single code base, there are still cases
where serving a mobile-specific version can be better adapted.

For those cases, serving mobile-specific sites to users on mobile
devices can be helpful. For that to work, the server needs to be aware,
at HTML serving time, whether the user is on a mobile device or not.

Sites that wish to serve mobile-specific sites using UA-CH can do that
using the `Sec-CH-UA-Mobile` headers that are sent by default on every
request.

##### 1.2.3.3. Low-powered devices

Some sites serve different content to low powered devices that cannot
deal with CPU intensive tasks, large video and images, etc. Such content
adaptation typically uses the device model information that's integrated
in the current `User-Agent` string for that purpose, relying on
server-side databases to convert device models into memory, CPU power,
and other categories on which they want to split their content.

If the dimension on which the split is made is memory, the Device-Memory
Client Hint can be used to make that distinction. Otherwise, with UA-CH,
sites can still retrieve the device model by opting in to the
`Sec-CH-UA-Model` hint.

Both of these hints are not sent by default, so require some extra work.

Top-level origins will need to send
`Accept-CH: Device-Memory, Sec-CH-UA-Model` headers with their responses
to opt-in to receiving those hints. In cases where they absolutely need
to perform that adaptation on every navigation request, a redirect would
be required here in the case where the hints are not present in a
browser that supports them. Alternatively, they might use Critical-CH to
have the client handle the additional request/response roundtrip.

Third-party origins that need to perform such adaptation would need
[delegation](https://github.com/WICG/client-hints-infrastructure#cross-origin-hint-delegation)
from the top-level origin. The top-level origin would need to opt-in
using `Accept-CH`, as well as add `Permissions-Policy` headers that
delegate those hints to the third-party origin.

##### 1.2.3.4. OS specific styles

Some sites may wish to tailor their interfaces to match the user's OS.
While progressive enhancement is likely to be a better path here (e.g.
through the application of different button styles using script), there
may be cases where folks would wish to deliver tailored inline styles
based on the platform and platform version.

Those cases are very similar to the case discussed above (in
\"Low-powered devices\"), only with the `Sec-CH-UA-Platform` and
`Sec-CH-UA-Platform-Version` hints.

##### 1.2.3.5. OS integration

Similarly, some sites would want to change links to OS specific ones
(e.g. [Android intent
links](https://developer.chrome.com/multidevice/android/intents)).
While, again, progressive enhancement can be used to modify those links
using script, rather than bake them into the HTML, some sites may prefer
server-side adaptation.

Again, like the \"OS specific styles\" case, they'd need to use the
`Sec-CH-UA-Platform` and `Sec-CH-UA-Platform-Version` hints to do so.

##### 1.2.3.6. Browser and OS specific experiments

Some servers may like to limit their multi variant experimentation to
specific browsers, specific platforms or specific versions of any of the
above. For experiments that are limited to browser and version, those
sites can use the `Sec-CH-UA` values sent by default on requests. If
they require the platform and its version, they could use the default
`Sec-CH-UA-Platform` hint but would have to request the
`Sec-CH-UA-Platform-Version` hint, or use client-side scripts to control
the experimentation.

#### 1.2.4. User login notification

Many sites, especially security sensitive ones, like to notify their
users when a log-in from a new device happens. That enables users to be
aware of those logins, and take action in case it's not a login that's
done by them or on their behalf.

For those notifications to be meaningful, sites need to recognize and
communicate the commercial brand of the browser to the user. These
messages often also include the platform and its version in order to
make sure the user knows which device is in question.

Since such messaging doesn't require any server-side adaptation, it's
better for this case to use the `userAgentData.getHighEntropyValues()`
method in order to retrieve the required information.

#### 1.2.5. Download of appropriate binary executables

Some sites are used to download binary executables of native
applications, and need to be able to propose the right binary to the
user by default. The right binary executable for the current user
depends on a few factors: their operating system, its version, its
bitness, as well as their CPU architecture.

In order to tackle that use case, download sites can opt-in to receive
the `Sec-CH-UA-Platform`, `Sec-CH-UA-Platform-Version`,
`Sec-CH-UA-Arch`, and `Sec-CH-UA-Bitness` hints (or query them through
the API), in order to ensure the right binary is offered to the user by
default.

#### 1.2.6. Conversion modeling

Some machine learning models use various details from the `User-Agent`
string in order to estimate various things about users of those user
agents. Similar modeling would still be possible, but will require
explicit opt-in to collect the required bits of information.

#### 1.2.7. Vulnerability filtering

In some environments, proxy servers may be used to verify that the
different users accessing information are not doing so from obsolete
devices that are potentially vulnerable to security issues. While the
browser and version information available from `Sec-CH-UA` can provide
some information, the browser and OS full version are often useful for
that kind of analysis.

Such proxies would have to add a redirect step, or use one of the two
[Client Hint reliability
mechanisms](https://github.com/WICG/client-hints-infrastructure/blob/main/reliability.md#client-hint-reliability)
that opts-in to getting the browser full version and the platform
version in order to continue to get access to those hints.

#### 1.2.8. Logs and debugging

Many services log the `User-Agent` string today and can use it in
various ways when analyzing past traffic or when trying to debug errors
related to their service. Those services will have to use the lower
entropy values available through `Sec-CH-UA` for logging purposes, or
opt-in to receive higher-entropy hints. The latter doesn't seem like
something services should do just for forensic purposes. On the other
hand, when specific issues are encountered, it may make sense for those
services to opt-in to receive more details on the user agent, or use the
`userAgentData.getHighEntropyValues()` API for that purpose.

#### 1.2.9. Fingerprinting

User fingerprinting is the practice of gathering multiple bits of user
information from multiple sources and intersecting them together to
create a unique signature of the user, that would enable to recognize
them to be recognized later on, even if they clear state from their
browsers (e.g. by deleting cookies).

For those cases, the origin needs to gather as much entropy as possible,
so it is likely to collect all the hints.

##### 1.2.9.1. Spam filtering and bot detection

This is a case of fingerprinting that is not user-hostile, and therefore
one we would like to preserve. With UA-CH this will be initially enabled
by active collection of the various hints.

We hope that alternative methods or APIs will exist to address the spam
filtering and bot detection use cases in the future.

##### 1.2.9.2. Persistent user tracking

This is a case of fingerprinting that this proposal *explicitly tries to
make harder*. Like the case of \"spam filtering\", it would still be
feasible to actively collect all the hints about the user as bits of
entropy.

##### 1.2.9.3. Blocking known bots and crawlers

Currently, the `User-Agent` string is often used as a brute-force way to
block known bots and crawlers. There's a concern that moving \"normal\"
traffic to expose less entropy by default will also make it easier for
bots to hide in the crowd. While there's some truth to that, that's not
enough reason for making the crowd be more personally identifiable.

Similar to the spam filtering case, there's hope that alternative
methods would be able to replace `User-Agent` string matching for this
use case.

## 2. Infrastructure

This specification depends on Client Hints Infrastructure, HTTP Client
Hints, Infra Standard, and Permissions Policy.
[\[CLIENT-HINTS-INFRASTRUCTURE\]](#biblio-client-hints-infrastructure "Client Hints Infrastructure")
[\[RFC8942\]](#biblio-rfc8942 "HTTP Client Hints")
[\[INFRA\]](#biblio-infra "Infra Standard")
[\[permissions-policy-1\]](#biblio-permissions-policy-1 "Permissions Policy")

Some of the terms used in this specification are defined in Structured
Field Values for HTTP.
[\[rfc9651\]](#biblio-rfc9651 "Structured Field Values for HTTP")

## 3. User Agent Hints

The following sections define a number of HTTP request header fields
that expose detail about a given [user
agent](https://infra.spec.whatwg.org/#user-agent), which servers can opt-into receiving via the Client
Hints infrastructure defined in
[\[RFC8942\]](#biblio-rfc8942 "HTTP Client Hints").
The definitions below assume that each [user
agent](https://infra.spec.whatwg.org/#user-agent) has defined a number of properties for itself:

- [brand] - The [user
 agent](https://infra.spec.whatwg.org/#user-agent)'s commercial name (e.g., \"cURL\", \"Edge\", \"The
 World's Best Web Browser\"), which MUST be shorter than 32 [ASCII
 alpha](https://infra.spec.whatwg.org/#ascii-alpha) characters.

- [form-factors] - The form-factors of a
 device, historically represented as a
 \<[deviceCompat](https://compat.spec.whatwg.org/#devicecompat)\> token in the User-Agent string (e.g., \"Tablet\",
 \"VR\", etc.)

- [full version] - The build version
 (e.g., \"72.0.3245.12\", \"3.14159\", or \"297.70E04154A\") that
 corresponds to the [user
 agent](https://infra.spec.whatwg.org/#user-agent), or any of the brands in its
 [brands](#user-agent-brands) list.

- [model] - The [user
 agent](https://infra.spec.whatwg.org/#user-agent)'s device model (e.g., \"\", or \"Pixel 2 XL\")

- [mobileness] - A boolean indicating
 if the [user
 agent](https://infra.spec.whatwg.org/#user-agent)'s device is a mobile device. (e.g., ?0 or ?1)

- [platform brand] - The [user
 agent](https://infra.spec.whatwg.org/#user-agent)'s operating system's commercial name. (e.g.,
 \"Windows\", \"iOS\", or \"AmazingOS\")

- [platform version] - The [user
 agent](https://infra.spec.whatwg.org/#user-agent)'s operating system's version. (e.g., \"NT 6.0\",
 \"15\", or \"17G\")

- [platform architecture] - The
 [user
 agent](https://infra.spec.whatwg.org/#user-agent)'s underlying CPU architecture (e.g., \"ARM\", or
 \"x86\")

- [platform bitness] - The [user
 agent](https://infra.spec.whatwg.org/#user-agent)'s underlying CPU architecture bitness (e.g., \"32\"
 or \"64\")

- [significant version] - The
 marketing version which includes distinguishable web-exposed features
 (e.g., \"72\", \"3\", or \"12.1\"), corresponding to the [user
 agent](https://infra.spec.whatwg.org/#user-agent), or any of the brands in its
 [brands](#user-agent-brands) list (e.g., rendering engine or any other
 [equivalence
 classes](#user-agent-equivalence-class) full version).

- [wow64-ness] - A boolean indicating
 if the [user
 agent](https://infra.spec.whatwg.org/#user-agent)'s binary is running in 32-bit mode on 64-bit Windows.
 (e.g., ?0 or ?1)

[User
agents](https://infra.spec.whatwg.org/#user-agent) SHOULD keep these strings short and to the point, but
servers MUST accept arbitrary values for each, as they are all values
constructed at the [user
agent](https://infra.spec.whatwg.org/#user-agent)'s whim.

[User
agents](https://infra.spec.whatwg.org/#user-agent) MUST map higher-entropy [platform
architecture](#user-agent-platform-architecture) values to the following buckets:

- x86 CPU architectures =\> \"x86\"

- ARM CPU architectures =\> \"arm\"

Other CPU architectures could be mapped into one of these values in case
that makes sense, or be mapped to the empty string.

[User
agents](https://infra.spec.whatwg.org/#user-agent) SHOULD return the empty string or a fictitious value
for [platform
architecture](#user-agent-platform-architecture) or [platform
bitness](#user-agent-platform-bitness) unless the user's platform is one where both the
following conditions apply:

- Binary download of executables is likely.

- Different CPU architectures are likely to require different binary
 executable resources, and different binary executable resources are
 likely to be available.

[User
agents](https://infra.spec.whatwg.org/#user-agent) SHOULD return the empty string for
[model](#user-agent-model) if
[mobileness](#user-agent-mobileness) is false. [User
agents](https://infra.spec.whatwg.org/#user-agent) SHOULD return the empty string for
[model](#user-agent-model)
except on platforms where the model is typically exposed.

[User
agents](https://infra.spec.whatwg.org/#user-agent) MAY return the empty string for hints of type
`sf-string`, `false` for hints of type `sf-boolean`, or any other
fictitious value, for privacy, compatibility, or other reasons, given a
request for any the following hints: [full
version](#user-agent-full-version), [platform
architecture](#user-agent-platform-architecture), [platform
bitness](#user-agent-platform-bitness),
[wow64-ness](#user-agent-wow64-ness) or
[model](#user-agent-model).

Whenever the Client Hints property `property` is requested
for the given [environment settings
object](https://html.spec.whatwg.org/multipage/webappapis.html#environment-settings-object) `environment settings`, run the following
steps:

1. Let `emulated client hints` be [emulated UA Client
 Hints](#emulated-ua-client-hints) associated with for
 `environment settings`.

2. If `emulated client hints` is not null and
 `emulated client hints`'s `property` is not
 undefined, return `emulated client hints`'s
 `property`.

3. Return the implementation-defined value of `property`.

### 3.1. The \'Sec-CH-UA\' Header Field

The [`Sec-CH-UA`] request header field gives a server
information about a [user
agent](https://infra.spec.whatwg.org/#user-agent)'s
[branding](#user-agent-brand)
and [significant
version](#user-agent-significant-version). It is a [Structured
Header](https://tools.ietf.org/html/rfc9651#) whose value MUST be a
[list](https://tools.ietf.org/html/rfc9651#section-3.1)
[\[rfc9651\]](#biblio-rfc9651 "Structured Field Values for HTTP").
The list's items MUST be
[string](https://tools.ietf.org/html/rfc9651#section-3.3.3). The value of each item SHOULD include a \"v\"
parameter, indicating the [user
agent](https://infra.spec.whatwg.org/#user-agent)'s version.

The header's ABNF is:

```
Sec-CH-UA = sf-list
```

To [return the `Sec-CH-UA` value for a
request], perform the following
steps:

1. Let `brands` be the result of running [create
 brands](#create-brands) with
 \"significant version\".

2. Let `list` be the result of [creating a brand-version
 list](#create-a-brand-version-list), with `brands` and \"significant
 version\".

3. Return the output of running [serializing a
 list](https://tools.ietf.org/html/rfc9651#section-4.1.1) with `list`.

 Unlike most Client Hints, since it's included in the
[low entropy hint
table](https://wicg.github.io/client-hints-infrastructure/#low-entropy-hint-table), the `Sec-CH-UA` header will be sent by default,
whether or not the server opted-into receiving the header via an
`Accept-CH` header (although it can still be controlled by its
[policy-controlled client hints
feature](https://wicg.github.io/client-hints-infrastructure/#policy-controlled-client-hints-features). It is considered low entropy because it includes only
the [user
agent](https://infra.spec.whatwg.org/#user-agent)'s branding information, and the significant version
number (both of which are fairly clearly sniffable by \"examining the
structure of other headers and by testing for the availability and
semantics of the features introduced or modified between releases of a
particular browser\"
[\[Janc2014\]](#biblio-janc2014 "Technical analysis of client identification mechanisms")).

[`Sec-CH-UA`](#http-headerdef-sec-ch-ua) reveals the major version for each brand in the
[brands](#user-agent-brands) list. For use cases requiring the [full
version](#user-agent-full-version), see
[`Sec-CH-UA-Full-Version-List`](#http-headerdef-sec-ch-ua-full-version-list).

### 3.2. The \'Sec-CH-UA-Arch\' Header Field

The [`Sec-CH-UA-Arch`] request header field gives a server
information about the architecture of the platform on which a given
[user
agent](https://infra.spec.whatwg.org/#user-agent) is executing. It is a [Structured
Header](https://tools.ietf.org/html/rfc9651#) whose value MUST be a
[string](https://tools.ietf.org/html/rfc9651#section-3.3.3)
[\[rfc9651\]](#biblio-rfc9651 "Structured Field Values for HTTP").

The header's ABNF is:

```
Sec-CH-UA-Arch = sf-string
```

### 3.3. The \'Sec-CH-UA-Bitness\' Header Field

The [`Sec-CH-UA-Bitness`] request header field
gives a server information about the [platform
bitness](#user-agent-platform-bitness) of the architecture of the platform on which a given
[user
agent](https://infra.spec.whatwg.org/#user-agent) is executing. It is a [Structured
Header](https://tools.ietf.org/html/rfc9651#) whose value MUST be a
[string](https://tools.ietf.org/html/rfc9651#section-3.3.3)
[\[rfc9651\]](#biblio-rfc9651 "Structured Field Values for HTTP").

The header's ABNF is:

```
Sec-CH-UA-Bitness = sf-string
```

### 3.4. The \'Sec-CH-UA-Form-Factors\' Header Field

The [`Sec-CH-UA-Form-Factors`] request header field
gives a server information about the [user
agent](https://infra.spec.whatwg.org/#user-agent)'s
[form-factors](#user-agent-form-factors). It is a [Structured
Header](https://tools.ietf.org/html/rfc9651#) whose value MUST be a
[list](https://tools.ietf.org/html/rfc9651#section-3.1)
[\[rfc9651\]](#biblio-rfc9651 "Structured Field Values for HTTP").
In order to avoid providing additional fingerprinting entropy, the
header's values MUST be given in lexical order, and values are
case-sensitive.

The header SHOULD describe the form-factors of the device using one or
more of the following common form-factor values: \"Desktop\",
\"Automotive\", \"Mobile\", \"Tablet\", \"XR\", \"EInk\", or \"Watch\".
All applicable form-factor values SHOULD be included.

NOTE:

The form-factors of a user-agent describe how the user interacts with
the user-agent. The meanings of the allowed values are:

- \"Desktop\" refers to a user-agent running on a personal computer.

- \"Automotive\" refers to a user-agent embedded in a vehicle, where the
 user may be responsible for operating the vehicle and unable to attend
 to small details.

- \"Mobile\" refers to small, touch-oriented device typically carried on
 a user's person.

- \"Tablet\" refers to a touch-oriented device larger than \"Mobile\"
 and not typically carried on a user's person.

- \"XR\" refers to immersive devices that augment or replace the
 environment around the user.

- \"EInk\" refers to a device characterized by slow screen updates and
 limited or no color resolution.

- \"Watch\" refers to a mobile device with a tiny screen (typically less
 than 2 [in](https://drafts.csswg.org/css-values-4/#absolute-lengths)),
 carried in such a way that the user can glance at it quickly.

A new value should be proposed and added to the specification when there
is a new form-factor that users interact with in a meaningfully
different way; a compelling use-case where sites would like to change
how they interact with users on that device; and no reliable way to
identify that new form-factor using existing hints.

The header's ABNF is:

```
Sec-CH-UA-Form-Factors = sf-list
```

### 3.5. The \'Sec-CH-UA-Full-Version\' Header Field

**`Sec-CH-UA-Full-Version` is deprecated and will be removed in the
future. Developers should use
[`Sec-CH-UA-Full-Version-List`](#sec-ch-ua-full-version-list) instead.**

The [`Sec-CH-UA-Full-Version`] request header field
gives a server information about the user agent's [full
version](#user-agent-full-version). It is a [Structured
Header](https://tools.ietf.org/html/rfc9651#) whose value MUST be a
[string](https://tools.ietf.org/html/rfc9651#section-3.3.3)
[\[rfc9651\]](#biblio-rfc9651 "Structured Field Values for HTTP").

The header's ABNF is:

```
Sec-CH-UA-Full-Version = sf-string
```

### 3.6. The \'Sec-CH-UA-Full-Version-List\' Header Field

The
[`Sec-CH-UA-Full-Version-List`] request header field
gives a server information about the [full
version](#user-agent-full-version) for each brand in its
[brands](#user-agent-brands) list. It is a [Structured
Header](https://tools.ietf.org/html/rfc9651#) whose value MUST be a
[list](https://tools.ietf.org/html/rfc9651#section-3.1)
[\[rfc9651\]](#biblio-rfc9651 "Structured Field Values for HTTP").

The header's ABNF is:

```
Sec-CH-UA-Full-Version-List = sf-list
```

To [return the `Sec-CH-UA-Full-Version-List` value for a
request], perform the
following steps:

1. Let `brands` be the result of running [create
 brands](#create-brands)
 with \"full version\".

2. Let `list` be the result of [create a brand-version
 list](#create-a-brand-version-list), with `brands` and \"full version\".

3. Return the output of running [serializing a
 list](https://tools.ietf.org/html/rfc9651#section-4.1.1) with `list` as input.

### 3.7. The \'Sec-CH-UA-Mobile\' Header Field

The [`Sec-CH-UA-Mobile`] request header field
gives a server information about whether or not a [user
agent](https://infra.spec.whatwg.org/#user-agent) prefers a \"mobile\" user experience. It is a
[Structured
Header](https://tools.ietf.org/html/rfc9651#) whose value MUST be a
[boolean](https://tools.ietf.org/html/rfc9651#section-3.3.6)
[\[rfc9651\]](#biblio-rfc9651 "Structured Field Values for HTTP").

The header's ABNF is:

```
Sec-CH-UA-Mobile = sf-boolean
```

 Like `Sec-CH-UA` above, since it's included in the [low
entropy hint
table](https://wicg.github.io/client-hints-infrastructure/#low-entropy-hint-table), the `Sec-CH-UA-Mobile` header will be sent by default,
whether or not the server opted-into receiving the header via an
`Accept-CH` header (although it can still be controlled by its
[policy-controlled client hints
feature](https://wicg.github.io/client-hints-infrastructure/#policy-controlled-client-hints-features)). It is considered low entropy because it is a single
bit of information directly controllable by the user.

### 3.8. The \'Sec-CH-UA-Model\' Header Field

The [`Sec-CH-UA-Model`] request header field
gives a server information about the device on which a given [user
agent](https://infra.spec.whatwg.org/#user-agent) is executing. It is a [Structured
Header](https://tools.ietf.org/html/rfc9651#) whose value MUST be a
[string](https://tools.ietf.org/html/rfc9651#section-3.3.3)
[\[rfc9651\]](#biblio-rfc9651 "Structured Field Values for HTTP").

The header's ABNF is:

```
Sec-CH-UA-Model = sf-string
```

### 3.9. The \'Sec-CH-UA-Platform\' Header Field

The [`Sec-CH-UA-Platform`] request header field
gives a server information about the platform on which a given [user
agent](https://infra.spec.whatwg.org/#user-agent) is executing. It is a [Structured
Header](https://tools.ietf.org/html/rfc9651#) whose value MUST be a
[string](https://tools.ietf.org/html/rfc9651#section-3.3.3)
[\[rfc9651\]](#biblio-rfc9651 "Structured Field Values for HTTP").
Its value SHOULD match one of the following common platform values:
\"Android\", \"Chrome OS\", \"Fuchsia\", \"iOS\", \"Linux\", \"macOS\",
\"Windows\", or \"Unknown\".

The header's ABNF is:

```
Sec-CH-UA-Platform = sf-string
```

 Like `Sec-CH-UA` above, since it's included in the [low
entropy hint
table](https://wicg.github.io/client-hints-infrastructure/#low-entropy-hint-table), the `Sec-CH-UA-Platform` header will be sent by
default, whether or not the server opted-into receiving the header via
an `Accept-CH` header (although it can still be controlled by its
[policy-controlled client hints
feature](https://wicg.github.io/client-hints-infrastructure/#policy-controlled-client-hints-features)).

### 3.10. The \'Sec-CH-UA-Platform-Version\' Header Field

The
[`Sec-CH-UA-Platform-Version`] request header field
gives a server information about the [platform
version](#user-agent-platform-version) on which a given [user
agent](https://infra.spec.whatwg.org/#user-agent) is executing. It is a [Structured
Header](https://tools.ietf.org/html/rfc9651#) whose value MUST be a
[string](https://tools.ietf.org/html/rfc9651#section-3.3.3)[\[rfc9651\]](#biblio-rfc9651 "Structured Field Values for HTTP").
Its value is the result of [getting the platform
version](#get-the-platform-version) with [platform
brand](#user-agent-platform-brand).

To [get the platform version], given a string
`platform`, run the following steps:

1. If `platform` is either \"Linux\" or \"Fuchsia\":

 1. Return the empty string.

2. If `platform` is \"Android\":

 1. Let `platformReturnedVersionString` be the result of
 querying the OS's `android.os.Build.VERSION.RELEASE` string.

 2. Return the result of [creating a unified platform version
 string](#create-a-unified-platform-version-string) with
 `platformReturnedVersionString`.

3. If `platform` is \"iOS\":

 1. Let `platformReturnedVersionString` be the result of
 querying the `UIDevice` object returned by `currentDevice` and
 reading its `systemVersion`.

 2. Return the result of [creating a unified platform version
 string](#create-a-unified-platform-version-string) with
 `platformReturnedVersionString`.

4. If `platform` is \"Windows\":

 1. If available (i.e., on Windows 10 or higher), let
 `platformReturnedVersionString` be the result of
 querying the `Windows.Foundation.UniversalApiContract` integer
 version and converting it to a string. Otherwise, let
 `platformReturnedVersionString` be the result of
 [getting the legacy Windows version
 number](#get-the-legacy-windows-version-number).

 2. Return the result of [creating a unified platform version
 string](#create-a-unified-platform-version-string) with
 `platformReturnedVersionString`.

5. Let `platformVersionComponentList` be a
 [list](https://infra.spec.whatwg.org/#list).

6. If `platform` is \"macOS\":

 1. Let `macOSVersion` be the `operatingSystemVersion`
 property of the `NSProcessInfo` object returned by getting the
 `processInfo` information agent.

 2. [Append](https://infra.spec.whatwg.org/#list-append) `macOSVersion`'s `majorVersion`,
 `minorVersion`, and `patchVersion` components (in that order) to
 `platformVersionComponentList`.

7. If `platform` is some other value:

 1. [Append](https://infra.spec.whatwg.org/#list-append) one to three version parts based on the format
 most likely to lead to interoperability with other browsers
 running on `platform` to
 `platformVersionComponentList`.

 2. While `platformVersionComponentList`'s length is less
 than 3,
 [append](https://infra.spec.whatwg.org/#list-append) \"0\" to
 `platformVersionComponentList`.

8. Return the result of the
 [concatenation](https://infra.spec.whatwg.org/#string-concatenate) of `platformVersionComponentList` with a
 U+002E FULL STOP (`.`) separator.

To [get the legacy Windows version
number], run the following steps:

1. Let `major` be the value of `OSVERSIONINFO`'s
 `dwMajorVersion` member returned from the Win32 `GetVersionEx` API.

2. Let `minor` be the value of `OSVERSIONINFO`'s
 `dwMinorVersion` member returned from the Win32 `GetVersionEx` API.

3. If `major` is `6` and `minor` is `3` (i.e.,
 Windows 8.1), return \"0.3\".

4. If `major` is `6` and `minor` is `2` (i.e.,
 Windows 8), return \"0.2\".

5. If `major` is `6` and `minor` is `1` (i.e.,
 Windows 7), return \"0.1\".

6. Otherwise, return \"0\".

To [create a unified platform version
string], given a string `input`, run the
following steps:

1. Let `platformVersionComponentList` be a
 [list](https://infra.spec.whatwg.org/#list) and `index` be 0.

2. Let `platformVersionUnprocessedTokenList` be the
 [list](https://infra.spec.whatwg.org/#list) returned by [strictly
 splitting](https://infra.spec.whatwg.org/#strictly-split) `input` on the U+002E FULL STOP
 character (`.`):

3. While `index` is less than 3:

 1. If `index` is less than the length of
 `platformVersionUnprocessedTokenList`:

 1. If
 `platformVersionUnprocessedTokenList`\[`index`\]
 is an unsigned integer, convert it to a string and
 [append](https://infra.spec.whatwg.org/#list-append) it to
 `platformVersionComponentList`.

 2. Otherwise,
 [append](https://infra.spec.whatwg.org/#list-append) \"0\" to
 `platformVersionComponentList`.

 2. Otherwise, if `index` is greater than or equal to the
 length of `platformVersionUnprocessedTokenList`:

 1. [Append](https://infra.spec.whatwg.org/#list-append) \"0\" to
 `platformVersionComponentList`.

 3. Increment `index` by 1.

4. Return the result of the
 [concatenation](https://infra.spec.whatwg.org/#string-concatenate) of `platformVersionComponentList` with a
 U+002E FULL STOP (`.`) separator.

The header's ABNF is:

```
Sec-CH-UA-Platform-Version = sf-string
```

### 3.11. The \'Sec-CH-UA-WoW64\' Header Field

The [`Sec-CH-UA-WoW64`] request header field
gives a server information about whether or not a [user
agent](https://infra.spec.whatwg.org/#user-agent) binary is running in 32-bit mode on 64-bit Windows. It
is a [Structured
Header](https://tools.ietf.org/html/rfc9651#) whose value MUST be a
[boolean](https://tools.ietf.org/html/rfc9651#section-3.3.6)
[\[rfc9651\]](#biblio-rfc9651 "Structured Field Values for HTTP").

The header's ABNF is:

```
Sec-CH-UA-WoW64 = sf-boolean
```

 These client hints can be evoked with the following set
of [client hints
tokens](https://wicg.github.io/client-hints-infrastructure/#client-hints-token): `Sec-CH-UA`, `Sec-CH-UA-Arch`, `Sec-CH-UA-Bitness`,
`Sec-CH-UA-Form-Factors`, `Sec-CH-UA-Full-Version`,
`Sec-CH-UA-Full-Version-List`, `Sec-CH-UA-Mobile`, `Sec-CH-UA-Model`,
`Sec-CH-UA-Platform`, `Sec-CH-UA-Platform-Version`, `Sec-CH-UA-WoW64`

## 4. Interface

```
dictionary NavigatorUABrandVersion {
 DOMString brand;
 DOMString version;
};

dictionary UADataValues {
 DOMString architecture;
 DOMString bitness;
 sequence<NavigatorUABrandVersion> brands;
 sequence<DOMString> formFactors;
 sequence<NavigatorUABrandVersion> fullVersionList;
 DOMString model;
 boolean mobile;
 DOMString platform;
 DOMString platformVersion;
 DOMString uaFullVersion; // deprecated in favor of fullVersionList
 boolean wow64;
};

dictionary UALowEntropyJSON {
 sequence<NavigatorUABrandVersion> brands;
 boolean mobile;
 DOMString platform;
};

[Exposed=(Window,Worker)]
interface NavigatorUAData {
 readonly attribute FrozenArray<NavigatorUABrandVersion> brands;
 readonly attribute boolean mobile;
 readonly attribute DOMString platform;
 Promise<UADataValues> getHighEntropyValues(sequence<DOMString> hints);
 UALowEntropyJSON toJSON();
};

interface mixin NavigatorUA {
 [SecureContext] readonly attribute NavigatorUAData userAgentData;
};

Navigator includes NavigatorUA;
WorkerNavigator includes NavigatorUA;
```

 The high-entropy portions of the user agent information
are retrieved through a
[`Promise`](https://webidl.spec.whatwg.org/#idl-promise), in order to give [user
agents](https://infra.spec.whatwg.org/#user-agent) the opportunity to gate their exposure behind
potentially time-consuming checks (e.g. by asking the user for their
permission).

### 4.1. Processing model

#### 4.1.1. `WindowOrWorkerGlobalScope`

Each [user
agent](https://infra.spec.whatwg.org/#user-agent) has an associated [brands], which is
a [list](https://infra.spec.whatwg.org/#list) created by running [create
brands](#create-brands) with
[significant
version](#user-agent-significant-version).

Every
[`WindowOrWorkerGlobalScope`](https://html.spec.whatwg.org/multipage/webappapis.html#windoworworkerglobalscope) object has an associated [brands frozen
array], which
is a
[`FrozenArray`](https://webidl.spec.whatwg.org/#idl-frozen-array)`<`[`NavigatorUABrandVersion`](#dictdef-navigatoruabrandversion)`>`. It is initially the result of
[creating a frozen
array](https://webidl.spec.whatwg.org/#dfn-create-frozen-array) from the [user
agent](https://infra.spec.whatwg.org/#user-agent)'s
[brands](#user-agent-brands).

Additionally, every
[`WindowOrWorkerGlobalScope`](https://html.spec.whatwg.org/multipage/webappapis.html#windoworworkerglobalscope) object has an associated [full version list frozen
array], which is a
[`FrozenArray`](https://webidl.spec.whatwg.org/#idl-frozen-array)`<`[`NavigatorUABrandVersion`](#dictdef-navigatoruabrandversion)`>`. It is the result of [creating a
frozen
array](https://webidl.spec.whatwg.org/#dfn-create-frozen-array) from running [create
brands](#create-brands) with
[full
version](#user-agent-full-version).

#### 4.1.2. Create brands

When asked to [create brands] with `version type`, run the
following steps:

1. Let `list` be a
 [list](https://infra.spec.whatwg.org/#list).

2. [Assert](https://infra.spec.whatwg.org/#assert) `version type` is either \"full
 version\" or \"significant version\".

3. For each [brand](#user-agent-brand) that represents the [user
 agent](https://infra.spec.whatwg.org/#user-agent)---or an [equivalence
 class](#user-agent-equivalence-class)---as `brand`:

 1. Let `version` be a
 [string](https://infra.spec.whatwg.org/#string), initialized accordingly:

 1. If `version type` is \"full version\", set
 `version` to a string that corresponds to the
 [full
 version](#user-agent-full-version).

 2. If `version type` is \"significant version\", set
 `version` to a string that corresponds to the
 [significant
 version](#user-agent-significant-version).

 2. Let `dict` be a new
 [`NavigatorUABrandVersion`](#dictdef-navigatoruabrandversion) dictionary, with
 [`brand`](#dom-navigatoruabrandversion-brand) set to `brand` and
 [`version`](#dom-navigatoruabrandversion-version) set to `version`.

 3. [Append](https://infra.spec.whatwg.org/#list-append) `dict` to `list`.

4. The [user
 agent](https://infra.spec.whatwg.org/#user-agent) SHOULD execute the following steps:

 1. [Append](https://infra.spec.whatwg.org/#list-append) one additional
 [item](https://infra.spec.whatwg.org/#list-item) to `list` containing a
 [`NavigatorUABrandVersion`](#dictdef-navigatoruabrandversion) dictionary, initialized with
 [`brand`](#dom-navigatoruabrandversion-brand) set to [arbitrary
 brand](#create-an-arbitrary-brand) and set
 [`version`](#dom-navigatoruabrandversion-version) to the result of [create an arbitrary
 version](#create-an-arbitrary-version) with `version type`.

 2. Randomize the order of the
 [items](https://infra.spec.whatwg.org/#list-item) in `list`.

 One approach to minimize caching variance when
 generating these random components could be to determine them at
 build time, and keep them identical throughout the lifetime of the
 [user
 agent](https://infra.spec.whatwg.org/#user-agent)'s significant version.

 See [§ 8.2 GREASE-like UA Brand Lists](#grease) for
 more details on when and why these randomization steps might be
 appropriate.

5. Return `list`.

An [equivalence class] represents a group of
browsers believed to be compatible with each other. A shared rendering
engine may form an [equivalence
class](#user-agent-equivalence-class), for example.

#### 4.1.3. Create arbitrary brand and version values

To [create an arbitrary brand], the [user
agent](https://infra.spec.whatwg.org/#user-agent) MUST run these steps:

1. Let `arbitraryBrand` be a
 [string](https://infra.spec.whatwg.org/#string) composed of [ASCII
 alpha](https://infra.spec.whatwg.org/#ascii-alpha) and 0x20 (SP). `arbitraryBrand` MUST
 contain one or more 0x20 (SP) bytes and be no longer than twenty
 [ASCII
 bytes](https://infra.spec.whatwg.org/#ascii-byte), and MUST not start or end with 0x20 (SP).

2. Let `arbitraryBrandList` be the result of [splitting
 `arbitraryBrand` on ASCII
 whitespace](https://infra.spec.whatwg.org/#split-on-ascii-whitespace).

3. Let `greaseyStack` be a
 [stack](https://infra.spec.whatwg.org/#stack).

4. Let `greaseyChars` be the
 [list](https://infra.spec.whatwg.org/#list) of [ASCII
 bytes](https://infra.spec.whatwg.org/#ascii-byte) « 0x20 (SP), 0x28 (left parenthesis), 0x29 (right
 parenthesis), 0x2D (-), 0x2E (.), 0x2F (/), 0x3A (:), 0x3B (;), 0x3D
 (=), 0x3F (?), 0x5F (\_) ».

5. Let `index` be 0.

6. While `index` is less than the
 [size](https://infra.spec.whatwg.org/#list-size) of `arbitraryBrandList` minus one:

 1. [Push](https://infra.spec.whatwg.org/#stack-push) a randomly selected
 [item](https://infra.spec.whatwg.org/#list-item) from `greaseyChars` onto
 `greaseyStack`.

 2. Increment `index` by 1.

7. Let `greaseyBrandList` be a
 [list](https://infra.spec.whatwg.org/#list) and set `index` to 0.

8. While `greaseyStack` [is not
 empty](https://infra.spec.whatwg.org/#list-is-empty):

 1. [Append](https://infra.spec.whatwg.org/#list-append)
 `arbitraryBrandList`\[`index`\] to
 `greaseyBrandList`.

 2. Let `item` be the result of
 [popping](https://infra.spec.whatwg.org/#stack-pop) from `greaseyStack`.

 3. [Append](https://infra.spec.whatwg.org/#list-append) `item` to
 `greaseyBrandList`.

 4. Increment `index` by 1.

9. [Append](https://infra.spec.whatwg.org/#list-append)
 `arbitraryBrandList`\[`index`\] to
 `greaseyBrandList`.

10. Return the result of [stripping leading and trailing ASCII
 whitespace](https://infra.spec.whatwg.org/#strip-leading-and-trailing-ascii-whitespace) from the
 [concatenation](https://infra.spec.whatwg.org/#string-concatenate) of `greaseyBrandList` (with no
 separator).

This algorithm should result in an arbitrary brand without leading or
trailing `greaseyChars`, as implementation experience has
shown these are not web-compatible.

In addition, despite [Structured
Headers](https://tools.ietf.org/html/rfc9651#) allowing for escaped 0x22 (\\\") and 0x5C (\\\\) inside
a
[string](https://tools.ietf.org/html/rfc9651#section-3.3.3), these characters have also created compatibility
issues with firewalls.

To [create an arbitrary version] given
`version type`, run the following steps:

1. [Assert](https://infra.spec.whatwg.org/#assert) `version type` is either \"full
 version\" or \"significant version\".

2. Let `arbitrary version` be a
 [string](https://infra.spec.whatwg.org/#string), initialized accordingly:

 1. If `version type` is \"full version\", set
 `arbitrary version` to a string that matches the
 format of the [full
 version](#user-agent-full-version), but not the value.

 2. If `version type` is \"significant version\", set
 `arbitrary version` to a string that matches the
 format of [significant
 version](#user-agent-significant-version), but not the value.

3. Return `arbitrary version`.

 User Agents may decide to send arbitrarily low versions
to ensure proper version checking, and should vary them over time.

#### 4.1.4. Create a brand-version list

To [create a brand-version list] given `brands` and
`version type`, perform the following steps:

1. Let `list` be a
 [list](https://infra.spec.whatwg.org/#list), initially empty.

2. [Assert](https://infra.spec.whatwg.org/#assert) `version type` is either \"full
 version\" or \"significant version\".

3. For each `brand` in `brands`:

 1. Let `version` be a string, initialized accordingly:

 1. If `version type` is \"full version\", set
 `version` to a string that corresponds to the
 [full
 version](#user-agent-full-version).

 2. If `version type` is \"significant version\", set
 `version` to a string that corresponds to the
 [significant
 version](#user-agent-significant-version).

 2. Let `parameter` be a
 [dictionary](https://webidl.spec.whatwg.org/#dfn-dictionary), initially empty.

 3. Set `parameter`\[\"param_key\"\] to \"v\".

 4. Set `parameter`\[\"param_value\"\] to
 `version`.

 5. Let `pair` be a tuple comprised of
 `brand`'s
 [`brand`](#dom-navigatoruabrandversion-brand) and `parameter`.

 6. [Append](https://infra.spec.whatwg.org/#list-append) `pair` to `list`.

4. Return `list`.

#### 4.1.5. Getters

On getting, the
[`brands`](#dom-navigatoruadata-brands) attribute MUST return
[this](https://webidl.spec.whatwg.org/#this)'s [relevant global
object](https://html.spec.whatwg.org/multipage/webappapis.html#concept-relevant-global)'s [brands frozen
array](#windoworworkerglobalscope-brands-frozen-array).

On getting, the
[`mobile`](#dom-navigatoruadata-mobile) attribute must return the [user
agent](https://infra.spec.whatwg.org/#user-agent)'s
[mobileness](#user-agent-mobileness).

On getting, the
[`platform`](#dom-navigatoruadata-platform) attribute must return the [user
agent](https://infra.spec.whatwg.org/#user-agent)'s [platform
brand](#user-agent-platform-brand).

#### 4.1.6. `getHighEntropyValues` method

The
[`getHighEntropyValues(``hints``)`] method MUST run these steps:

1. Let `p` be [a new
 promise](https://webidl.spec.whatwg.org/#a-new-promise) created in the [current
 realm](https://tc39.es/ecma262/#current-realm).

2. Let `uaData` be a new
 [`UADataValues`](#dictdef-uadatavalues).

3. set
 `uaData`\[\"[`brands`](#dom-uadatavalues-brands)\"\] to
 [this](https://webidl.spec.whatwg.org/#this)'s [relevant global
 object](https://html.spec.whatwg.org/multipage/webappapis.html#concept-relevant-global)'s [brands frozen
 array](#windoworworkerglobalscope-brands-frozen-array).

4. set
 `uaData`\[\"[`mobile`](#dom-uadatavalues-mobile)\"\] to the [user
 agent](https://infra.spec.whatwg.org/#user-agent)'s
 [mobileness](#user-agent-mobileness).

5. set
 `uaData`\[\"[`platform`](#dom-uadatavalues-platform)\"\] to the [user
 agent](https://infra.spec.whatwg.org/#user-agent)'s [platform
 brand](#user-agent-platform-brand).

6. If [this](https://webidl.spec.whatwg.org/#this)'s [relevant global
 object](https://html.spec.whatwg.org/multipage/webappapis.html#concept-relevant-global)'s [associated
 Document](https://html.spec.whatwg.org/multipage/nav-history-apis.html#concept-document-window) is not [allowed to
 use](https://html.spec.whatwg.org/multipage/iframe-embed-object.html#allowed-to-use) the
 [ch-ua-high-entropy-values](#ch-ua-high-entropy-values) feature, resolve `p` with
 `uaData`.

7. Otherwise, run the following steps [in
 parallel](https://html.spec.whatwg.org/multipage/infrastructure.html#in-parallel):

 1. If `hints`
 [contains](https://infra.spec.whatwg.org/#list-contain) \"architecture\", set
 `uaData`\[\"[`architecture`](#dom-uadatavalues-architecture)\"\] to the [user
 agent](https://infra.spec.whatwg.org/#user-agent)'s [platform
 architecture](#user-agent-platform-architecture).

 2. If `hints`
 [contains](https://infra.spec.whatwg.org/#list-contain) \"bitness\", set
 `uaData`\[\"[`bitness`](#dom-uadatavalues-bitness)\"\] to the [user
 agent](https://infra.spec.whatwg.org/#user-agent)'s [platform
 bitness](#user-agent-platform-bitness).

 3. If `hints`
 [contains](https://infra.spec.whatwg.org/#list-contain) \"formFactors\", set
 `uaData`\[\"[`formFactors`](#dom-uadatavalues-formfactors)\"\] to the [user
 agent](https://infra.spec.whatwg.org/#user-agent)'s
 [form-factors](#user-agent-form-factors).

 4. If `hints`
 [contains](https://infra.spec.whatwg.org/#list-contain) \"fullVersionList\", set
 `uaData`\[\"[`fullVersionList`](#dom-uadatavalues-fullversionlist)\"\] to
 [this](https://webidl.spec.whatwg.org/#this)'s [relevant global
 object](https://html.spec.whatwg.org/multipage/webappapis.html#concept-relevant-global)'s [full version list frozen
 array](#windoworworkerglobalscope-full-version-list-frozen-array).

 5. If `hints`
 [contains](https://infra.spec.whatwg.org/#list-contain) \"model\", set
 `uaData`\[\"[`model`](#dom-uadatavalues-model)\"\] to the [user
 agent](https://infra.spec.whatwg.org/#user-agent)'s
 [model](#user-agent-model).

 6. If `hints`
 [contains](https://infra.spec.whatwg.org/#list-contain) \"platformVersion\", set
 `uaData`\[\"[`platformVersion`](#dom-uadatavalues-platformversion)\"\] to the result of [getting the platform
 version](#get-the-platform-version) with [platform
 brand](#user-agent-platform-brand).

 7. If `hints`
 [contains](https://infra.spec.whatwg.org/#list-contain) \"uaFullVersion\", set
 `uaData`\[\"[`uaFullVersion`](#dom-uadatavalues-uafullversion)\"\]

 8. If `hints`
 [contains](https://infra.spec.whatwg.org/#list-contain) \"wow64\", set
 `uaData`\[\"[`wow64`](#dom-uadatavalues-wow64)\"\] to the user agent's
 [wow64-ness](#user-agent-wow64-ness).

 9. [Queue a
 task](https://html.spec.whatwg.org/multipage/webappapis.html#queue-a-task) on the [permission task
 source](https://w3c.github.io/permissions/#dfn-permissions-task-source) to
 [resolve](https://webidl.spec.whatwg.org/#resolve) `p` with `uaData`.

8. Return `p`.

#### 4.1.7. `toJSON` method

The [`toJSON()`] method MUST run these
steps:

1. Let `uaLowEntropyData` be a new
 [`UALowEntropyJSON`](#dictdef-ualowentropyjson)

2. Set
 `uaLowEntropyData`\[\"[`brands`](#dom-ualowentropyjson-brands)\"\] to
 [this](https://webidl.spec.whatwg.org/#this)'s [relevant global
 object](https://html.spec.whatwg.org/multipage/webappapis.html#concept-relevant-global)'s [brands frozen
 array](#windoworworkerglobalscope-brands-frozen-array).

3. Set
 `uaLowEntropyData`\[\"[`mobile`](#dom-ualowentropyjson-mobile)\"\] to the [user
 agent](https://infra.spec.whatwg.org/#user-agent)'s
 [mobileness](#user-agent-mobileness).

4. Set
 `uaLowEntropyData`\[\"[`platform`](#dom-ualowentropyjson-platform)\"\] to the [user
 agent](https://infra.spec.whatwg.org/#user-agent)'s [platform
 brand](#user-agent-platform-brand).

5. Return `uaLowEntropyData`

## 5. Automation

For the purposes of user-agent automation and application testing, this
document defines extensions to the
[\[WebDriver-BiDi\]](#biblio-webdriver-bidi "WebDriver BiDi")
specification.

### 5.1. Definitions

```
UserAgentClientHintsCommand = (
 userAgentClientHints.SetClientHintsOverrideCommand
)
```

A [brand version] is a
[struct](https://infra.spec.whatwg.org/#struct) with:

- [item](https://infra.spec.whatwg.org/#struct-item) named [brand], which is a string;

- [item](https://infra.spec.whatwg.org/#struct-item) named [version], which
 is a string.

An [user agent client hints] is a
[struct](https://infra.spec.whatwg.org/#struct) with:

- [item](https://infra.spec.whatwg.org/#struct-item) named [brands], which is a list of[brand
 version](#brand-version) pairs
 or undefined, initially undefined;

- [item](https://infra.spec.whatwg.org/#struct-item) named [full
 version], which is
 a string or undefined, initially undefined;

- [item](https://infra.spec.whatwg.org/#struct-item) named [full version
 list], which is
 a list of [brand version](#brand-version) or undefined, initially undefined;

- [item](https://infra.spec.whatwg.org/#struct-item) named [mobile], which is a boolean or undefined, initially undefined;

- [item](https://infra.spec.whatwg.org/#struct-item) named [model], which is a string or undefined, initially undefined;

- [item](https://infra.spec.whatwg.org/#struct-item) named [platform], which is a string or undefined, initially undefined;

- [item](https://infra.spec.whatwg.org/#struct-item) named [platform
 version], which is
 a string or undefined, initially undefined;

- [item](https://infra.spec.whatwg.org/#struct-item) named
 [architecture], which is
 a string or undefined, initially undefined;

- [item](https://infra.spec.whatwg.org/#struct-item) named [bitness], which is a string or undefined, initially undefined;

- [item](https://infra.spec.whatwg.org/#struct-item) named [wow64], which is a boolean or undefined, initially undefined.

A [remote
end](https://w3c.github.io/webdriver/#dfn-remote-ends) has associated [emulated client
hints], which is a
[struct](https://infra.spec.whatwg.org/#struct) with:

- [item](https://infra.spec.whatwg.org/#struct-item) named [default emulated client
 hints], which is a [user agent client
 hints](#user-agent-client-hints) or null, initially null;

- [item](https://infra.spec.whatwg.org/#struct-item) named [emulated client hints per user
 contexts], which is a weak map between [user
 context](https://w3c.github.io/webdriver-bidi/#user-context) and [user agent client
 hints](#user-agent-client-hints), initially empty;

- [item](https://infra.spec.whatwg.org/#struct-item) named [emulated client hints per
 navigables], which is a weak map between
 [navigables](https://html.spec.whatwg.org/multipage/document-sequences.html#navigable) and [user agent client
 hints](#user-agent-client-hints), initially empty.

### 5.2. The userAgentClientHints.setClientHintsOverride command

The
[userAgentClientHints.setClientHintsOverride] command
sets or removes emulated user agent client hints for a list of
[navigables](https://html.spec.whatwg.org/multipage/document-sequences.html#navigable) or [user
context](https://w3c.github.io/webdriver-bidi/#user-context), or globally.

Command Type

: ```
 userAgentClientHints.SetClientHintsOverrideCommand = {
 method: "userAgentClientHints.setClientHintsOverride",
 params: {
 clientHints: userAgentClientHints.ClientHintsMetadata / null,
 ? contexts: [+text],
 ? userContexts: [+text],
 }
 }

 userAgentClientHints.ClientHintsMetadata = {
 ? brands: [* userAgentClientHints.BrandVersion],
 ? fullVersionList: [* userAgentClientHints.BrandVersion],
 ? platform: text,
 ? platformVersion: text,
 ? architecture: text,
 ? model: text,
 ? mobile: bool,
 ? bitness: text,
 ? wow64: bool,
 ? formFactors: [* text];
 }

 userAgentClientHints.BrandVersion = {
 brand: text,
 version: text
 }
 ```

Return Type

: ```
 userAgentClientHints.SetClientHintsOverrideResult =
 ```

The [emulated UA Client Hints] associated with [environment
settings
object](https://html.spec.whatwg.org/multipage/webappapis.html#environment-settings-object) `environment settings`, are the result of
running the following steps:

1. Let `related navigables` be the result of [get related
 navigables](https://w3c.github.io/webdriver-bidi/#get-related-navigables) with `environment settings`.

2. For each `navigable` or `related navigables`:

 1. Let `top-level navigable` be `navigable`'s
 [top-level
 traversable](https://html.spec.whatwg.org/multipage/document-sequences.html#nav-top).

 2. Let `user context` be
 `top-level navigable`'s [associated user
 context](https://w3c.github.io/webdriver-bidi/#associated-user-context).

 3. If [emulated client
 hints](#emulated-client-hints)'s [emulated client hints per
 navigables](#emulated-client-hints-emulated-client-hints-per-navigables) contains `top-level navigable`,
 return [emulated client
 hints](#emulated-client-hints)'s [emulated client hints per
 navigables](#emulated-client-hints-emulated-client-hints-per-navigables)\[`top-level navigable`\].

 4. If [emulated client
 hints](#emulated-client-hints)'s [emulated client hints per user
 contexts](#emulated-client-hints-emulated-client-hints-per-user-contexts) contains `user context`, return
 [emulated client
 hints](#emulated-client-hints)'s [emulated client hints per user
 contexts](#emulated-client-hints-emulated-client-hints-per-user-contexts)\[`user context`\].

3. Let `default emulated client hints` be [emulated client
 hints](#emulated-client-hints)'s [default emulated client
 hints](#emulated-client-hints-default-emulated-client-hints).

4. If `default emulated client hints` is not null, return
 `default emulated client hints`.

5. Return null.

The [remote end
steps](https://w3c.github.io/webdriver/#dfn-remote-end-steps) given `command parameters` are:

1. If `command parameters`
 [contains](https://infra.spec.whatwg.org/#map-exists) \"`userContexts`\" and
 `command parameters`
 [contains](https://infra.spec.whatwg.org/#map-exists) \"`contexts`\", return
 [error](https://w3c.github.io/webdriver/#dfn-error) with [error
 code](https://w3c.github.io/webdriver/#dfn-error-code) [invalid
 argument](https://w3c.github.io/webdriver/#dfn-invalid-argument).

2. Let `emulated client hints` be
 `command parameters`\[\"`clientHints`\"\].

3. If `command parameters`
 [contains](https://infra.spec.whatwg.org/#map-exists) \"`contexts`\":

4. Let `navigables` be the result of
 [trying](https://w3c.github.io/webdriver/#dfn-try) to [get valid top-level traversables by
 ids](https://w3c.github.io/webdriver-bidi/#get-valid-top-level-traversables-by-ids) with
 `command parameters`\[\"`contexts`\"\].

5. For each `navigable` of `navigables`:

 1. If `emulated client hints` is null,
 [remove](https://infra.spec.whatwg.org/#map-remove) `navigable` [emulated client
 hints](#emulated-client-hints)'s [emulated client hints per
 navigables](#emulated-client-hints-emulated-client-hints-per-navigables).

 2. Otherwise,
 [set](https://infra.spec.whatwg.org/#map-set) [emulated client
 hints](#emulated-client-hints)'s [emulated client hints per
 navigables](#emulated-client-hints-emulated-client-hints-per-navigables)\[`navigable`\] to
 `emulated client hints`.

6. Return
 [success](https://w3c.github.io/webdriver/#dfn-success) with data null.

7. If `command parameters`
 [contains](https://infra.spec.whatwg.org/#map-exists) \"`userContexts`\":

8. Let `user contexts` be the result of
 [trying](https://w3c.github.io/webdriver/#dfn-try) to [get valid user
 contexts](https://w3c.github.io/webdriver-bidi/#get-valid-user-contexts) with
 `command parameters`\[\"`userContexts`\"\].

9. For each `user context` of `user contexts`:

 1. If `emulated client hints` is null,
 [remove](https://infra.spec.whatwg.org/#map-remove) `user context` from [emulated client
 hints](#emulated-client-hints)'s [emulated client hints per user
 contexts](#emulated-client-hints-emulated-client-hints-per-user-contexts).

 2. Otherwise,
 [set](https://infra.spec.whatwg.org/#map-set) [emulated client
 hints](#emulated-client-hints)'s [emulated client hints per user
 contexts](#emulated-client-hints-emulated-client-hints-per-user-contexts)\[`user context`\] to
 `emulated client hints`.

10. Return
 [success](https://w3c.github.io/webdriver/#dfn-success) with data null.

11. [Set](https://infra.spec.whatwg.org/#map-set) [emulated client
 hints](#emulated-client-hints)'s [default emulated client
 hints](#emulated-client-hints-default-emulated-client-hints) to `emulated client hints`.

12. Return
 [success](https://w3c.github.io/webdriver/#dfn-success) with data null.

## 6. Permissions-Policy Integration

This specification defines a [policy-controlled
feature](https://w3c.github.io/webappsec-permissions-policy/#policy-controlled-feature) identified by the string
\"[`ch-ua-high-entropy-values`]\" which has a [default
allowlist](https://w3c.github.io/webappsec-permissions-policy/#policy-controlled-feature-default-allowlist) of `'*'`. This determines if a given document is
allowed to return [high-entropy client
hint](https://wicg.github.io/client-hints-infrastructure/#high-entropy-client-hint) values via the
[`getHighEntropyValues()`](#dom-navigatoruadata-gethighentropyvalues-hints-hints) API.

 If a given document is not allowed to use the
`"ch-ua-high-entropy-values"` feature, the `getHighEntropyValues()` API
will continue to return the low-entropy values for convenience.

## 7. Security and Privacy Considerations

### 7.1. Secure Transport

Client Hints will not be delivered to non-secure endpoints (see the
secure transport requirements in Section 2.2.1 of
[\[RFC8942\]](#biblio-rfc8942 "HTTP Client Hints")).
This means that [user
agent](https://infra.spec.whatwg.org/#user-agent) information will not be leaked over plaintext channels,
reducing the opportunity for network attackers to build a profile of a
given agent's behavior over time.

### 7.2. Delegation

Client Hints will be delegated from top-level pages via Permissions
Policy
([\[permissions-policy-1\]](#biblio-permissions-policy-1 "Permissions Policy")).
This reduces the likelihood that [user
agent](https://infra.spec.whatwg.org/#user-agent) information will be delivered along with subresource
requests, which reduces the potential for [passive
fingerprinting](https://w3c.github.io/fingerprinting-guidance/#dfn-passive-fingerprinting).

That delegation is defined as part of [append client hints to
request](https://wicg.github.io/client-hints-infrastructure/#abstract-opdef-append-client-hints-to-request).

### 7.3. Fingerprinting

The *primary goal* of User Agent Client Hints is to reduce the amount of
default entropy exposed to the web at large through the User-Agent
header field, which may be used for [passive
fingerprinting](https://w3c.github.io/fingerprinting-guidance/#dfn-passive-fingerprinting) purposes.

A [user
agent](https://infra.spec.whatwg.org/#user-agent) is able to decide which hints it provides, with the
expectation that no more information is provided than would be included
in an unredacted User-Agent header field. A [user
agent](https://infra.spec.whatwg.org/#user-agent) can provide an empty string for any value that it does
not wish to provide, or refuse to return a hint entirely.

However, it will still be possible for some, or all, hints to be
requested and used for [active
fingerprinting](https://w3c.github.io/fingerprinting-guidance/#dfn-active-fingerprinting) purposes by first or delegated third parties. As noted
in [§ 7.4 Access Restrictions](#access), [user
agents](https://infra.spec.whatwg.org/#user-agent) should consider policies to restrict or reduce access
to parties that are known to [actively
fingerprint](https://w3c.github.io/fingerprinting-guidance/#dfn-active-fingerprinting) their users.

[User
agents](https://infra.spec.whatwg.org/#user-agent) should take care to not introduce fingerprinting
vectors through GREASE-like brand lists that might be unique for an
individual or a very small group of users. Rather, a strategy should be
employed where the arbitrary brand is shared across many users (e.g.,
stable across major versions for all users).

### 7.4. Access Restrictions

The information in the Client Hints defined above reveals quite a bit of
information about the user agent and the device upon which it runs.
[User
agents](https://infra.spec.whatwg.org/#user-agent) ought to exercise judgement before granting access to
this information, and MAY impose restrictions above and beyond the
secure transport and delegation requirements noted above. For instance,
[user
agents](https://infra.spec.whatwg.org/#user-agent) could choose to reveal [platform
architecture](#user-agent-platform-architecture) or [platform
bitness](#user-agent-platform-bitness) only on requests it intends to download, giving the
server the opportunity to serve the right binary. Likewise, they could
offer users control over the values revealed to servers, or gate access
on explicit user interaction via a permission prompt or via a settings
interface.

## 8. Implementation Considerations

### 8.1. The \'User-Agent\' Header

[User
agents](https://infra.spec.whatwg.org/#user-agent) SHOULD deprecate usage of the `User-Agent` header by
reducing its information granularity in favor of the Client Hints model
described in this document. The header is likely to be impossible to
remove entirely in the near-term, as existing sites\' content
negotiation code will continue to require its presence (see
[\[Rossi2015\]](#biblio-rossi2015 "The Microsoft Edge Rendering Engine that makes the Web just work")
for a recent example of a new browser's struggles in this area).

One approach which might be advisable could be for each [user
agent](https://infra.spec.whatwg.org/#user-agent) to lock the value of its `User-Agent` header, ensuring
backwards compatibility by maintaining the crufty declarations of \"like
Gecko\" and \"AppleWebKit/537.36\" on into eternity. This can ratchet
over time, first freezing the version number, then shifting platform and
model information to something reasonably generic in order to reduce the
fingerprint the header provides.

### 8.2. GREASE-like UA Brand Lists

History has shown us that there are real incentives for [user
agents](https://infra.spec.whatwg.org/#user-agent) to lie about their branding in order to thread the
needle of sites\' sniffing scripts, and prevent their users from being
blocked by UA-based allow/block lists.

Resetting expectations may help to prevent abuse of the
[brands](#user-agent-brands) list in the short term, but probably won't help in the
long run. The world of network protocols introduced the notion of
[GREASE]
[\[I-D.ietf-tls-grease\]](#biblio-i-dietf-tls-grease "Applying GREASE to TLS Extensibility").
We could borrow from that concept to tackle this problem.

[User
agents](https://infra.spec.whatwg.org/#user-agent)\'
[brands](#user-agent-brands) containing more than a single entry could encourage
standardized processing of the
[brands](#user-agent-brands) list. By randomly including additional, intentionally
incorrect, comma-separated entries with arbitrary ordering, they would
reduce the chance that we ossify on a few required strings.

Let's examine a few examples:

- In order to avoid sites from barring unknown browsers from their allow
 lists, Chrome could send a UA set that includes an non-existent
 browser, and which varies once in a while.

 - `"Chrome"; v="73", "(Not;Browser"; v="12"`

- In order to enable [equivalence
 classes](#user-agent-equivalence-class) based on Chromium versions, Chrome could add the
 rendering engine and its version to that.

 - `"Chrome"; v="73", "(Not;Browser"; v="12", "Chromium"; v="73"`

- In order to encourage sites to rely on [equivalence
 classes](#user-agent-equivalence-class) based on Chromium versions rather than exact UA
 sniffing, Chrome might remove itself from the set entirely.

 - `"(Not;Browser"; v="12", Chromium"; v="73"`

- Browsers based on Chromium may use a similar UA string, but use their
 own brand as part of the set, enabling sites to count them.

 - `"Chrome"; v="73", "Xwebs mega"; v="60", "Chromium"; v="73", "(Not;Browser"; v="12"`

[User
agents](https://infra.spec.whatwg.org/#user-agent) MUST include more than a single value in
[brands](#user-agent-brands), where one of these values is an arbitrary value.

The value order in
[brands](#user-agent-brands) MUST change over time to prevent receivers of the
header from relying on certain values being in certain locations in the
list.

When choosing GREASE strategies, [user
agents](https://infra.spec.whatwg.org/#user-agent) SHOULD keep caching variance and analytics use cases in
mind and minimize variance among identical [user
agent](https://infra.spec.whatwg.org/#user-agent) versions.

 One approach to minimize variance for caching and
analytics could be to determine the GREASE parts of the UA set at build
time, and keep them identical throughout the lifetime of the [user
agent](https://infra.spec.whatwg.org/#user-agent)'s significant version.

### 8.3. The \'Sec-CH-\' prefix

Restricting user-land JavaScript code from influencing and modifying
UA-CH headers has various security related advantages. At the same time,
there don't seem to be any legitimate
[use-cases](https://github.com/WICG/ua-client-hints#use-cases) which
require such user-land rewriting.

As such and based on [discussions with the
TAG](https://github.com/w3ctag/design-reviews/issues/320), it seems
reasonable to forbid write access to these headers from JavaScript (e.g.
through `fetch` or Service Workers), and demarcate them as
browser-controlled client hints so they can be documented and included
in requests without triggering CORS preflights.

Therefore, request headers defined in this specification include a
`Sec-CH-` prefix.

## 9. IANA Considerations

This document intends to define the `Sec-CH-UA`, `Sec-CH-UA-Arch`,
`Sec-CH-UA-Bitness`, `Sec-CH-UA-Form-Factors`, `Sec-CH-UA-Full-Version`,
`Sec-CH-UA-Mobile`, `Sec-CH-UA-Model`, `Sec-CH-UA-Platform`,
`Sec-CH-UA-Platform-Version`, `Sec-CH-UA-WoW64`, and the
`Sec-CH-UA-Full-Version-List` HTTP request header fields, and register
them in the permanent message header field registry
([\[RFC3864\]](#biblio-rfc3864 "Registration Procedures for Message Header Fields")).

It also intends to deprecate usage of the `User-Agent` header field.

### 9.1. \'Sec-CH-UA\' Header Field

Header field name: Sec-CH-UA

Applicable protocol: http

Status: standard

Author/Change controller: IETF

Specification document: this specification ([§ 3.1 The \'Sec-CH-UA\'
Header Field](#sec-ch-ua))

### 9.2. \'Sec-CH-UA-Arch\' Header Field

Header field name: Sec-CH-UA-Arch

Applicable protocol: http

Status: standard

Author/Change controller: IETF

Specification document: this specification ([§ 3.2 The
\'Sec-CH-UA-Arch\' Header Field](#sec-ch-ua-arch))

### 9.3. \'Sec-CH-UA-Bitness\' Header Field

Header field name: Sec-CH-UA-Bitness

Applicable protocol: http

Status: standard

Author/Change controller: IETF

Specification document: this specification ([§ 3.3 The
\'Sec-CH-UA-Bitness\' Header Field](#sec-ch-ua-bitness))

### 9.4. \'Sec-CH-UA-Form-Factors\' Header Field

Header field name: Sec-CH-UA-Form-Factors

Applicable protocol: http

Status: standard

Author/Change controller: IETF

Specification document: this specification ([§ 3.4 The
\'Sec-CH-UA-Form-Factors\' Header Field](#sec-ch-ua-form-factors))

### 9.5. \'Sec-CH-UA-Full-Version\' Header Field

Header field name: Sec-CH-UA-Full-Version

Applicable protocol: http

Status: deprecated

Author/Change controller: IETF

Specification document: this specification ([§ 3.5 The
\'Sec-CH-UA-Full-Version\' Header Field](#sec-ch-ua-full-version))

### 9.6. \'Sec-CH-UA-Full-Version-List\' Header Field

Header field name: Sec-CH-UA-Full-Version-List

Applicable protocol: http

Status: standard

Author/Change controller: IETF

Specification document: this specification ([§ 3.6 The
\'Sec-CH-UA-Full-Version-List\' Header
Field](#sec-ch-ua-full-version-list))

### 9.7. \'Sec-CH-UA-Mobile\' Header Field

Header field name: Sec-CH-UA-Mobile

Applicable protocol: http

Status: standard

Author/Change controller: IETF

Specification document: this specification ([§ 3.7 The
\'Sec-CH-UA-Mobile\' Header Field](#sec-ch-ua-mobile))

### 9.8. \'Sec-CH-UA-Model\' Header Field

Header field name: Sec-CH-UA-Model

Applicable protocol: http

Status: standard

Author/Change controller: IETF

Specification document: this specification ([§ 3.8 The
\'Sec-CH-UA-Model\' Header Field](#sec-ch-ua-model))

### 9.9. \'Sec-CH-UA-Platform\' Header Field

Header field name: Sec-CH-UA-Platform

Applicable protocol: http

Status: standard

Author/Change controller: IETF

Specification document: this specification ([§ 3.9 The
\'Sec-CH-UA-Platform\' Header Field](#sec-ch-ua-platform))

### 9.10. \'Sec-CH-UA-Platform-Version\' Header Field

Header field name: Sec-CH-UA-Platform-Version

Applicable protocol: http

Status: standard

Author/Change controller: IETF

Specification document: this specification ([§ 3.10 The
\'Sec-CH-UA-Platform-Version\' Header
Field](#sec-ch-ua-platform-version))

### 9.11. \'Sec-CH-UA-WoW64\' Header Field

Header field name: Sec-CH-UA-WoW64

Applicable protocol: http

Status: standard

Author/Change controller: IETF

Specification document: this specification ([§ 3.11 The
\'Sec-CH-UA-WoW64\' Header Field](#sec-ch-ua-wow64))

### 9.12. \'User-Agent\' Header Field

Header field name: User-Agent

Applicable protocol: http

Status: deprecated

Author/Change controller: IETF

Specification document: this specification ([§ 8.1 The \'User-Agent\'
Header](#user-agent)), and Section 5.5.3 of
[\[rfc9110\]](#biblio-rfc9110 "HTTP Semantics")

## 10. Acknowledgments

Thanks to Aaron Tagliaboschi, Ali Beyad, ArkUmbra, Dustin Mitchell, Erik
Anderson, jasonwee, Luke Williams, Mike West, Martin Thomson, and Toru
Kobayashi for valuable feedback and contributions to this specification.
