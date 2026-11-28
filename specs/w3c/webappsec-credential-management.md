<!-- Credential Management Level 1. W3C Editor's Draft 22 November 2026, https://w3c.github.io/webappsec-credential-management/ (fetched 2026-11-28) -->

## 1. Introduction

*This section is not normative.*

Signing into websites is more difficult than it should be. The user
agent is in a unique position to improve the experience in a number of
ways, and most modern user agents have recognized this by providing some
measure of *credential management* natively in the browser. For example,
users can save usernames and passwords for websites; those
[credentials](#concept-credential) are later autofilled into sign-in forms, albeit with
varying degrees of success.

The
[`autocomplete`](https://html.spec.whatwg.org/multipage/forms.html#attr-fe-autocomplete) attribute offers a declarative mechanism by
which websites can work with user agents to improve the latter's ability
to detect and fill sign-in forms by marking specific fields as
\"username\" or \"password\", and user agents implement a wide variety
of detection heuristics to work with websites which haven't taken the
time to provide this detail in markup.

While this combination of heuristic and declarative detection works
relatively well, the status quo leaves some large gaps where detection
is problematic. Sites with uncommon sign-in mechanisms (submitting
credentials via
[`XMLHttpRequest`](https://xhr.spec.whatwg.org/#xmlhttprequest)
[\[XMLHTTPREQUEST\]](#biblio-xmlhttprequest "XMLHttpRequest Level 1"),
for instance) are difficult to reliably detect, as is the increasingly
common case in which users wish to authenticate themselves using a
federated identity provider. Allowing websites to more directly interact
with the user agent's [credential
manager](#credential-manager) would allow the [credential
manager](#credential-manager) to be more accurate on the one hand, and to assist
users with federated sign-in on the other.

These use cases are explored in more detail in [§ 1.1 Use
Cases](#use-cases) and in [Credential Management: Use Cases and
Requirements](https://w3c.github.io/webappsec/usecases/credentialmanagement/);
this specification attempts to address many of the requirements that
document outlines by defining a Credential Manager API which a website
can use to request
[credentials](#concept-credential) for a user, and to ask the user agent to persist
credentials when a user signs in successfully.

 The API defined here is intentionally small and simple:
it does not intend to provide authentication in and of itself, but is
limited to providing an interface to the existing [credential
managers](#credential-manager) implemented by existing user agents. That functionality
is valuable *right now*, without significant effort on the part of
either vendors or authors. There's certainly quite a bit more which
could be done, of course. See [§ 9 Future Work](#teh-futur) for some
thoughts we've punted for now, but which could be explored in future
iterations of this API.

### 1.1. Use Cases

Modern user agents generally offer users the capability to save
passwords when signing into a website, and likewise offer the capability
to fill those passwords into sign-in forms fully- or semi-automatically
when users return to a website. From the perspective of a website, this
behavior is completely invisible: the website doesn't know that
passwords have been stored, and it isn't notified that passwords have
been filled. This is both good and bad. On the one hand, a user agent's
password manager works regardless of whether or not a site cooperates,
which is excellent for users. On the other, the password managers\'
behaviors are a fragile and proprietary hodgepodge of heuristics meant
to detect and fill sign-in forms, password change forms, etc.

A few problems with the status quo stand out as being particularly
noteworthy:

- User agents have an incredibly difficult time helping users with
 federated identity providers. While detecting a username/password form
 submission is fairly straightforward, detecting sign-in via a
 third-party is quite difficult to reliably do well. It would be nice
 if a website could help the user agent understand the intent behind
 the redirects associated with a typical federated sign-in action.

- Likewise, user agents struggle to detect more esoteric sign-in
 mechanisms than simple username/password forms. Authors increasingly
 asynchronously sign users in via
 [`XMLHttpRequest`](https://xhr.spec.whatwg.org/#xmlhttprequest) or similar mechanisms in order to improve the
 experience and take more control over the presentation. This is good
 for users, but tough for user agents to integrate into their password
 managers. It would be nice if a website could help the user agent make
 sense of the sign-in mechanism they choose to use.

- Finally, changing passwords is less well-supported than it could be if
 the website explicitly informed the user agent that credentials had
 changed.

## 2. Core API

From a developer's perspective, a [credential] is an object which allows a
developer to make an authentication decision for a particular action.
This section defines a generic and extensible
[`Credential`](#credential)
interface which serves as a base class for
[credentials](#concept-credential) defined in this and other documents, along with a set
of APIs hanging off of
[`navigator.credentials.*`](#credentialscontainer) which enable developers to obtain them.

Various [credential
types](#credential-type-registry-credential-type) are each represented to JavaScript as an interface
which
[inherits](https://webidl.spec.whatwg.org/#dfn-inherit), either directly or indirectly, from the
[`Credential`](#credential)
interface. This document defines two such interfaces,
[`PasswordCredential`](#passwordcredential) and
[`FederatedCredential`](#federatedcredential). Other specifications, for example
[\[WEBAUTHN\]](#biblio-webauthn "Web Authentication:An API for accessing Public Key Credentials Level 1"),
define other credential types.

A [credential](#concept-credential) is [effective] for a particular
[origin](https://html.spec.whatwg.org/multipage/origin.html#concept-origin) if it is accepted as authentication on that origin.
Even if a credential is effective at a particular point in time, the UA
can't assume that the same credential will be effective at any future
time, for a couple reasons:

1. A password credential may stop being effective if the account holder
 changes their password.

2. A credential made from a token received over SMS is likely to only
 be effective for a single use.

Single-use
[credentials](#concept-credential) are generated by a [credential
source],
which could be a private key, access to a federated account, the ability
to receive SMS messages at a particular phone number, or something else.
Credential sources are not exposed to Javascript or explicitly
represented in this specification. To unify the model, we consider a
password to be a credential source on its own, which is simply copied to
create password credentials.

Even though the UA can't assume that an effective credential will still
be effective if used a second time, or that a credential source that has
generated an effective credential will be able to generate a second
effective credential in the future, the second is more likely than the
first. By recording (with
[`store()`](#dom-credentialscontainer-store)) which credentials have been effective in the past, the
UA has a better chance of [offering](#user-mediated-selection) effective
credential sources to the user in the future.

### 2.1. Infrastructure

A [credential manager] is an application, hardware device, or service
that
[stores](#concept-credential-store), organizes, manages, and allows
[choosing](#credential-chooser) credentials. Example credential managers include
digital wallets, password managers, and
[passkey](https://w3c.github.io/webauthn/#passkey) managers.

User agents MUST internally provide a [credential
store], which is a vendor-specific, opaque
storage mechanism to record which
[credentials](#concept-credential) have been
[effective](#credential-effective). It offers the following capabilities for
[credential](#concept-credential) access and persistence:

1. [Store a
 credential] for later retrieval. This accepts a
 [credential](#concept-credential), and inserts it into the [credential
 store](#concept-credential-store).

2. [Retrieve a list of
 credentials]. This accepts an arbitrary filter, and returns a set of
 [credentials](#concept-credential) that match the filter.

3. [Modify a
 credential]. This accepts a
 [credential](#concept-credential), and overwrites the state of an existing
 [credential](#concept-credential) in the [credential
 store](#concept-credential-store).

Additionally, the [credential
store](#concept-credential-store) should maintain a [`prevent silent access`
flag] for
[origins](https://html.spec.whatwg.org/multipage/origin.html#concept-origin) (which is set to `true` unless otherwise specified). An
origin [requires user mediation] if its flag is
set to `true`.

 The importance of user mediation is discussed in more
detail in [§ 5 User Mediation](#user-mediation).

 The [credential
store](#concept-credential-store) is an internal implementation detail of a user agent's
implementation of the API specified in this document, and is not exposed
to the web directly. More capabilities may be specified by other
documents in support of specific
[credential](#concept-credential) types.

This document depends on the Infra Standard for a number of foundational
concepts used in its algorithms and prose
[\[INFRA\]](#biblio-infra "Infra Standard").

Each [environment settings
object](https://html.spec.whatwg.org/multipage/webappapis.html#environment-settings-object) has an associated [active credential
types], a
[set](https://infra.spec.whatwg.org/#ordered-set) which is initially empty.

#### 2.1.1. Infrastructure Algorithms

##### 2.1.1.1. Same-Origin with its Ancestors

An [environment settings
object](https://html.spec.whatwg.org/multipage/webappapis.html#environment-settings-object) (`settings`) is [same-origin with its
ancestors] if the
following algorithm returns `true`:

1. If `settings`'s [relevant global
 object](https://html.spec.whatwg.org/multipage/webappapis.html#concept-relevant-global) has no [associated
 Document](https://html.spec.whatwg.org/multipage/nav-history-apis.html#concept-document-window), return `false`.

2. Let `document` be `settings`' [relevant global
 object](https://html.spec.whatwg.org/multipage/webappapis.html#concept-relevant-global)'s [associated
 Document](https://html.spec.whatwg.org/multipage/nav-history-apis.html#concept-document-window).

3. If `document` has no [browsing
 context](https://html.spec.whatwg.org/multipage/browsers.html#concept-document-bc), return `false`.

4. Let `origin` be `settings`'
 [origin](https://html.spec.whatwg.org/multipage/webappapis.html#concept-settings-object-origin).

5. Let `navigable` be `document`'s [node
 navigable](https://html.spec.whatwg.org/multipage/document-sequences.html#node-navigable).

6. While `navigable` has a non-null
 [parent](https://html.spec.whatwg.org/multipage/document-sequences.html#nav-parent):

 1. Set `navigable` to `navigable`'s
 [parent](https://html.spec.whatwg.org/multipage/document-sequences.html#nav-parent).

 2. If `navigable`'s [active
 document](https://html.spec.whatwg.org/multipage/document-sequences.html#nav-document)'s
 [origin](https://html.spec.whatwg.org/multipage/origin.html#concept-origin) is not [same
 origin](https://html.spec.whatwg.org/multipage/browsers.html#same-origin) with `origin`, return `false`.

7. Return `true`.

#### 2.1.2. Credential Type Registry

This registry maps [credential
types](#credential-type-registry-credential-type) (i.e.,
[`[[type]]`](#dom-credential-type-slot) values) to various values associated with a given
credential type. For example: the [Options Member
Identifier](#credential-type-registry-options-member-identifier) (formally, a [dictionary
member](https://webidl.spec.whatwg.org/#dfn-dictionary-member)
[identifier](https://webidl.spec.whatwg.org/#dfn-identifier)) used in
[`CredentialCreationOptions`](#dictdef-credentialcreationoptions) and
[`CredentialRequestOptions`](#dictdef-credentialrequestoptions) (i.e., \"options dictionaries\") by their
specifications.

 This registry is used by the [relevant credential
interface
objects](#credentialrequestoptions-relevant-credential-interface-objects) algorithm.

[Credential Type]\
[(in alphabetical order)]

[Options Member
Identifier]

[Appropriate Interface
Object]

[Get Permissions
Policy]

[Create Permissions
Policy]

[Types allowed in the same
[`get()`](#dom-credentialscontainer-get)
request]

Specification

Requestor Contact

digital-credential

digital

[`DigitalCredential`](https://w3c-fedid.github.io/digital-credentials/#dom-digitalcredential)

digital-credentials-get

digital-credentials-create

[empty](https://infra.spec.whatwg.org/#list-empty)

[\[DIGITAL-CREDENTIALS\]](#biblio-digital-credentials "Digital Credentials")

[W3C](https://www.w3.org/community/fed-id/)

federated

federated

[`FederatedCredential`](#federatedcredential)

null

null

password

This specification: [§ 4 Federated Credentials](#federated)

[W3C](https://www.w3.org/2011/webappsec/)

identity

identity

[`IdentityCredential`](https://w3c-fedid.github.io/FedCM/#identitycredential)

[identity-credentials-get](https://w3c-fedid.github.io/FedCM/#identity-credentials-get)

null

[empty](https://infra.spec.whatwg.org/#list-empty)

[\[FEDCM\]](#biblio-fedcm "Federated Credential Management API")

[W3C](https://www.w3.org/community/fed-id/)

otp

otp

[`OTPCredential`](https://wicg.github.io/web-otp#otpcredential)

[otp-credentials](https://wicg.github.io/web-otp/#otp-credentials-feature)

null

[empty](https://infra.spec.whatwg.org/#list-empty)

[\[WEB-OTP\]](#biblio-web-otp "WebOTP API")

[WICG](https://wicg.io/)

password

password

[`PasswordCredential`](#passwordcredential)

null

null

federated

This specification: [§ 3 Password Credentials](#passwords)

[W3C](https://www.w3.org/2011/webappsec/)

public-key

publicKey

[`PublicKeyCredential`](https://w3c.github.io/webauthn/#publickeycredential)

[publickey-credentials-get](https://w3c.github.io/webauthn/#publickey-credentials-get-feature)

[publickey-credentials-create](https://w3c.github.io/webauthn/#publickey-credentials-create-feature)

[empty](https://infra.spec.whatwg.org/#list-empty)

[\[WEBAUTHN\]](#biblio-webauthn "Web Authentication:An API for accessing Public Key Credentials Level 1")

[W3C](https://www.w3.org/blog/webauthn/)

##### 2.1.2.1. Registration Entry Requirements and Update Process

- Each [credential
 type](#credential-type-registry-credential-type) must be unique amongst the set of [credential
 types](#credential-type-registry-credential-type).

- Each registry entry must state the [dictionary
 member](https://webidl.spec.whatwg.org/#dfn-dictionary-member)
 [identifier](https://webidl.spec.whatwg.org/#dfn-identifier) (known as the [Options Member
 Identifier](#credential-type-registry-options-member-identifier) in the registry) used in the credential
 specification's extentions of
 [`CredentialCreationOptions`](#dictdef-credentialcreationoptions) and
 [`CredentialRequestOptions`](#dictdef-credentialrequestoptions).

- Each registry entry must state the [Appropriate Interface
 Object](#credential-type-registry-appropriate-interface-object)
 [identifier](https://webidl.spec.whatwg.org/#dfn-identifier) for the [credential
 type](#credential-type-registry-credential-type).

- Each registry entry must state the [Get Permissions
 Policy](#credential-type-registry-get-permissions-policy)
 [permission](https://w3c.github.io/permissions/#dfn-permission) used when executing [Request a
 `Credential`](#abstract-opdef-request-a-credential) for a [credential
 type](#credential-type-registry-credential-type), or null if no [permissions
 policy](https://html.spec.whatwg.org/multipage/dom.html#concept-document-permissions-policy) is specified.

- Each registry entry must state the [Create Permissions
 Policy](#credential-type-registry-create-permissions-policy)
 [permission](https://w3c.github.io/permissions/#dfn-permission) used when executing [Create a
 `Credential`](#abstract-opdef-create-a-credential) for a [credential
 type](#credential-type-registry-credential-type), or null if no [permissions
 policy](https://html.spec.whatwg.org/multipage/dom.html#concept-document-permissions-policy) is specified.

- Although
 [`get()`](#dom-credentialscontainer-get) requests support querying for multiple types in the
 same request, not all combinations are allowed. Each registry entry
 must state a
 [set](https://infra.spec.whatwg.org/#ordered-set) of [credential
 types](#credential-type-registry-credential-type) that denotes the [types allowed in the same get()
 request](#credential-type-registry-types-allowed-in-the-same-get-request) for that [credential
 type](#credential-type-registry-credential-type), or
 [empty](https://infra.spec.whatwg.org/#list-empty) if it cannot be mixed with any other type in the same
 [`get()`](#dom-credentialscontainer-get) request. Every [credential
 type](#credential-type-registry-credential-type) can be mixed with itself in the same
 [`get()`](#dom-credentialscontainer-get) request.

- Each registry entry must include a link that references a publicly
 available specification defining the [credential
 type](#credential-type-registry-credential-type) and the [dictionary
 member](https://webidl.spec.whatwg.org/#dfn-dictionary-member)
 [identifier](https://webidl.spec.whatwg.org/#dfn-identifier).

- Each registry entry's specification must include the requestor's
 contact information.

An update to this registry is an addition, change or deletion of a
[credential
type](#credential-type-registry-credential-type)'s registry entry. Any person can request an update to
this registry by pull requests to the
[webappsec-credential-management](https://github.com/w3c/webappsec-credential-management)
repository. The Web Applications Security Working Group will place it on
an upcoming meeting agenda and notify the requestor. Consideration and
disposition of the request is by consensus of the W3C Web Applications
Security Working Group. The Chair will then notify the requestor of the
outcome and update the registry accordingly.

### 2.2. The `Credential` Interface

```
[Exposed=Window, SecureContext]
interface Credential {
 readonly attribute USVString id;
 readonly attribute DOMString type;
 static Promise<boolean> isConditionalMediationAvailable();
};
```

[`id`], of type [USVString](https://webidl.spec.whatwg.org/#idl-USVString), readonly

: The credential's identifier. The requirements for the identifier are
 distinct for each type of
 [credential](#concept-credential). It might represent a username for
 username/password tuples, for example.

[`type`], of type [DOMString](https://webidl.spec.whatwg.org/#idl-DOMString), readonly

: This attribute's getter returns the value of the object's [interface
 object](https://webidl.spec.whatwg.org/#dfn-interface-object)'s
 [`[[type]]`](#dom-credential-type-slot) slot, which specifies the [credential
 type](#credential-credential-type) represented by this object.

[`isConditionalMediationAvailable()`]

: Returns a
 [`Promise`](https://webidl.spec.whatwg.org/#idl-promise) that
 [resolves](https://webidl.spec.whatwg.org/#resolve) with `true` if and only if the user agent supports
 the
 [`conditional`](#dom-credentialmediationrequirement-conditional) approach to [mediation of credential
 requests](#mediation-requirements) for the [credential
 type](#credential-credential-type), `false` otherwise.

 [`Credential`](#credential)'s default implementation of
 [`isConditionalMediationAvailable()`](#dom-credential-isconditionalmediationavailable):

 1. Return [a promise resolved
 with](https://webidl.spec.whatwg.org/#a-promise-resolved-with) with `false`.

 The specification for any [credential
 type](#credential-credential-type) supporting
 [`conditional`](#dom-credentialmediationrequirement-conditional) mediation must explicitly override this function to
 [resolve](https://webidl.spec.whatwg.org/#resolve) to `true`.

 If this function is not present,
 [`conditional`](#dom-credentialmediationrequirement-conditional) mediation is not supported for the [credential
 type](#credential-credential-type).

[`[[type]]`]

: The [`Credential`](#credential) [interface
 object](https://webidl.spec.whatwg.org/#dfn-interface-object) has an internal slot named `[[type]]`, which
 unsurprisingly contains a [string representing the credential
 type]. The slot's value is the empty string unless otherwise
 specified. See [§ 2.1.2 Credential Type
 Registry](#sctn-cred-type-registry) for a list of [credential
 types](#credential-type-registry-credential-type).

 The
 [`[[type]]`](#dom-credential-type-slot) slot's value will be the same for all credentials
 implementing a particular interface, which means that developers can
 rely on `obj.type` returning a string that unambiguously represents
 the specific kind of
 [`Credential`](#credential) they're dealing with.

[`[[discovery]]`]

: The [`Credential`](#credential) [interface
 object](https://webidl.spec.whatwg.org/#dfn-interface-object) has an internal slot named `[[discovery]]`,
 representing the mechanism by which the user agent can collect
 credentials of a given type. Its value is either
 \"[`credential store`]\" or
 \"[`remote`]\". The former value means that all available credential
 information is stored in the user agent's [credential
 store](#concept-credential-store), while the latter means that the user agent can
 discover credentials outside of those explicitly represented in the
 [credential
 store](#concept-credential-store) via interaction with some external device or
 service.

[`[[implicitMediation]]`]

: The [`Credential`](#credential) [interface
 object](https://webidl.spec.whatwg.org/#dfn-interface-object) has an internal slot named `[[implicitMediation]]`,
 which specifies the
 [`CredentialMediationRequirement`](#enumdef-credentialmediationrequirement) that is always enforced for this [credential
 type](#credential-credential-type), regardless of what the developer passes. Its value
 is `null` unless otherwise specified by a subtype.

 When
 [`[[implicitMediation]]`](#dom-credential-implicitmediation-slot) is not `null`, both [Request a
 `Credential`](#abstract-opdef-request-a-credential) and [Create a
 `Credential`](#abstract-opdef-create-a-credential) override the operation's mediation
 requirement with
 [`[[implicitMediation]]`](#dom-credential-implicitmediation-slot), and [Request a
 `Credential`](#abstract-opdef-request-a-credential) ignores
 [`uiMode`](#dom-credentialrequestoptions-uimode).

Talk to Tobie/Dominic about the
[interface
object](https://webidl.spec.whatwg.org/#dfn-interface-object) bits, here and in [§ 2.5.1 Request a
Credential](#algorithm-request), etc. I'm not sure I've gotten the
terminology right. [interface prototype
object](https://webidl.spec.whatwg.org/#dfn-interface-prototype-object), maybe?

Some [`Credential`](#credential) objects are [origin bound]: these
contain an internal slot named
[`[[origin]]`], which stores the
[origin](https://html.spec.whatwg.org/multipage/origin.html#concept-origin) for which the
[`Credential`](#credential)
may be [effective](#credential-effective).

Some credential types are
[origin
bound](#credential-origin-bound): a credential belongs to one
[origin](https://html.spec.whatwg.org/multipage/origin.html#concept-origin), and only that
[origin](https://html.spec.whatwg.org/multipage/origin.html#concept-origin) can use it. A
[`PasswordCredential`](#passwordcredential), for example, is only for the site that stored it.

A document has an [opaque
origin](https://html.spec.whatwg.org/multipage/browsers.html#concept-origin-opaque) if it is sandboxed without `allow-same-origin`, or if
it came from a `data:` URL. An [opaque
origin](https://html.spec.whatwg.org/multipage/browsers.html#concept-origin-opaque) serializes to `null`, and nothing can be recreated from
that, so there is no
[origin](https://html.spec.whatwg.org/multipage/origin.html#concept-origin) to bind a credential to. Therefore, operations
involving origin-bound credentials from such a document are rejected
with a
\"[`SecurityError`](https://webidl.spec.whatwg.org/#securityerror)\"
[`DOMException`](https://webidl.spec.whatwg.org/#idl-DOMException).

#### 2.2.1. `Credential` Internal Methods

The [`Credential`](#credential) [interface
object](https://webidl.spec.whatwg.org/#dfn-interface-object) features several [internal
methods](https://tc39.github.io/ecma262/#sec-ordinary-object-internal-methods-and-internal-slots) facilitating retrieval and storage of
[`Credential`](#credential)
objects, with default \"no-op\" implementations as specified in this
section, below.

Unless otherwise specified, each [interface
object](https://webidl.spec.whatwg.org/#dfn-interface-object) created for interfaces which
[inherit](https://webidl.spec.whatwg.org/#dfn-inherit) from
[`Credential`](#credential)
MUST provide implementations for at least one of these internal methods,
overriding [`Credential`](#credential)'s default implementations, as appropriate for the
[credential](#concept-credential) type. E.g., [§ 3.2 The PasswordCredential
Interface](#passwordcredential-interface), [§ 4.1 The
FederatedCredential Interface](#federatedcredential-interface), and
[\[WEBAUTHN\]](#biblio-webauthn "Web Authentication:An API for accessing Public Key Credentials Level 1").

##### [2.2.1.1. ][`[[CollectFromCredentialStore]]` internal method]
[`[[CollectFromCredentialStore]](origin, options, sameOriginWithAncestors)`] is called with an
[origin](https://html.spec.whatwg.org/multipage/webappapis.html#concept-settings-object-origin), a
[`CredentialRequestOptions`](#dictdef-credentialrequestoptions), and a boolean which is true if and only if the
caller's [environment settings
object](https://html.spec.whatwg.org/multipage/webappapis.html#environment-settings-object) is [same-origin with its
ancestors](#same-origin-with-its-ancestors). The algorithm returns a set of
[`Credential`](#credential)
objects from the user agent's [credential
store](#concept-credential-store) that match the options provided. If no matching
[`Credential`](#credential)
objects are available, the returned set will be empty.

[`Credential`](#credential)'s default implementation of
[`[[CollectFromCredentialStore]](origin, options, sameOriginWithAncestors)`](#dom-credential-collectfromcredentialstore-slot):

1. Return an empty set.

##### [2.2.1.2. ][`[[DiscoverFromExternalSource]]` internal method]
[`[[DiscoverFromExternalSource]](origin, options, sameOriginWithAncestors)`] is called [in
parallel](https://html.spec.whatwg.org/multipage/infrastructure.html#in-parallel) with an
[origin](https://html.spec.whatwg.org/multipage/webappapis.html#concept-settings-object-origin), a
[`CredentialRequestOptions`](#dictdef-credentialrequestoptions) object, and a boolean which is true if and only if the
caller's [environment settings
object](https://html.spec.whatwg.org/multipage/webappapis.html#environment-settings-object) is [same-origin with its
ancestors](#same-origin-with-its-ancestors). It returns a
[`Credential`](#credential)
if one can be returned given the options provided, `null` if no
credential is available, or throws an error if discovery fails (for
example, incorrect options could produce a
[`TypeError`](https://webidl.spec.whatwg.org/#exceptiondef-typeerror)). If this kind of
[`Credential`](#credential)
is only
[effective](#credential-effective) for a single use or a limited time, this method is
responsible for generating new
[credentials](#concept-credential) using a [credential
source](#credential-source).

[`Credential`](#credential)'s default implementation of
[`[[DiscoverFromExternalSource]](origin, options, sameOriginWithAncestors)`](#dom-credential-discoverfromexternalsource-slot):

1. Return `null`.

##### [2.2.1.3. ][`[[Store]]` internal method]
[`[[Store]](credential, sameOriginWithAncestors)`] is called [in
parallel](https://html.spec.whatwg.org/multipage/infrastructure.html#in-parallel) with a
[`Credential`](#credential), and a boolean which is true if and only if the
caller's [environment settings
object](https://html.spec.whatwg.org/multipage/webappapis.html#environment-settings-object) is [same-origin with its
ancestors](#same-origin-with-its-ancestors). The algorithm returns once
[`Credential`](#credential)
is persisted to the [credential
store](#concept-credential-store).

[`Credential`](#credential)'s default implementation of
[`[[Store]](credential, sameOriginWithAncestors)`](#dom-credential-store-slot):

1. Throw a `NotSupportedError`.

##### [2.2.1.4. ][`[[Create]]` internal method]
[`[[Create]](origin, options, sameOriginWithAncestors)`] is called [in
parallel](https://html.spec.whatwg.org/multipage/infrastructure.html#in-parallel) with an
[origin](https://html.spec.whatwg.org/multipage/webappapis.html#concept-settings-object-origin), a
[`CredentialCreationOptions`](#dictdef-credentialcreationoptions), and a boolean which is true if and only if the
caller's [environment settings
object](https://html.spec.whatwg.org/multipage/webappapis.html#environment-settings-object) is [same-origin with its
ancestors](#same-origin-with-its-ancestors). The algorithm either:

- creates a [`Credential`](#credential), or

- does not create a credential and returns `null`, or

- throws an error if creation fails due to exceptional situations (for
 example, incorrect options could produce a
 [`TypeError`](https://webidl.spec.whatwg.org/#exceptiondef-typeerror)).

When creating a [`Credential`](#credential), it will return an algorithm that takes a [global
object](https://html.spec.whatwg.org/multipage/webappapis.html#concept-settings-object-global) and returns an [interface
object](https://webidl.spec.whatwg.org/#dfn-interface-object) inheriting from
[`Credential`](#credential). This algorithm MUST be invoked from a
[task](https://html.spec.whatwg.org/multipage/webappapis.html#concept-task).

 This algorithm's steps are defined on a per-[credential
type](#credential-credential-type) basis.

[`Credential`](#credential)'s default implementation of
[`[[Create]](origin, options, sameOriginWithAncestors)`](#dom-credential-create-slot):

1. Return `null`.

#### 2.2.2. `CredentialUserData` Mixin

Some [`Credential`](#credential) objects contain data which aims to give users a
human-readable disambiguation mechanism in the [credential
chooser](#credential-chooser) by providing a friendly name and icon:

```
[SecureContext]
interface mixin CredentialUserData {
 readonly attribute USVString name;
 readonly attribute USVString iconURL;
};
```

[`name`], of type [USVString](https://webidl.spec.whatwg.org/#idl-USVString), readonly

: A name associated with the credential, intended as a
 human-understandable public name for display in a [credential
 chooser](#credential-chooser).

[`iconURL`], of type [USVString](https://webidl.spec.whatwg.org/#idl-USVString), readonly

: A URL pointing to an image for the credential, intended for display
 in a [credential
 chooser](#credential-chooser). This URL MUST be an [potentially trustworthy
 URL](https://w3c.github.io/webappsec-secure-contexts/#potentially-trustworthy-url).

### 2.3. `navigator.credentials`

Developers retrieve
[`Credential`](#credential)s and interact with the user agent's [credential
store](#concept-credential-store) via methods exposed on the
[`CredentialsContainer`](#credentialscontainer) interface, which hangs off the
[`Navigator`](https://html.spec.whatwg.org/multipage/system-state.html#navigator) object as
[`navigator.credentials`](#dom-navigator-credentials).

```
partial interface Navigator {
 [SecureContext, SameObject] readonly attribute CredentialsContainer credentials;
};
```

The [`credentials`] attribute
MUST return the
[`CredentialsContainer`](#credentialscontainer) associated with the [active
document](https://html.spec.whatwg.org/multipage/document-sequences.html#nav-document)'s [browsing
context](https://html.spec.whatwg.org/multipage/browsers.html#concept-document-bc).

 As discussed in [§ 6.3 Insecure
Sites](#insecure-sites), the credential management API is exposed only
in [Secure
Contexts](https://html.spec.whatwg.org/multipage/webappapis.html#secure-context).

```
[Exposed=Window, SecureContext]
interface CredentialsContainer {
 Promise<Credential?> get(optional CredentialRequestOptions options = );
 Promise<undefined> store(Credential credential);
 Promise<Credential?> create(optional CredentialCreationOptions options = );
 Promise<undefined> preventSilentAccess();
};

dictionary CredentialData {
 required USVString id;
};
```

[`get(options)`]

: When
 [`get()`](#dom-credentialscontainer-get) is called, the user agent MUST return the result of
 executing [Request a
 `Credential`](#abstract-opdef-request-a-credential) on
 [`options`](#dom-credentialscontainer-get-options-options).

 Arguments for the
 [CredentialsContainer.get(options)](#dom-credentialscontainer-get) method.

 Parameter

 Type

 Nullable

 Optional

 Description

 [`options`]

 [`CredentialRequestOptions`](#dictdef-credentialrequestoptions)

 [✘]

 [✔]

 The set of properties governing the scope of the request.

[`store(credential)`]

: When
 [`store()`](#dom-credentialscontainer-store) is called, the user agent MUST return the result of
 executing [Store a
 `Credential`](#abstract-opdef-store-a-credential) on
 [`credential`](#dom-credentialscontainer-store-credential-credential).

 Arguments for the
 [CredentialsContainer.store(credential)](#dom-credentialscontainer-store) method.

 Parameter

 Type

 Nullable

 Optional

 Description

 [`credential`]

 [`Credential`](#credential)

 [✘]

 [✘]

 The credential to be stored.

[`create(options)`]

: When
 [`create()`](#dom-credentialscontainer-create) is called, the user agent MUST return the result of
 executing [Create a
 `Credential`](#abstract-opdef-create-a-credential) on
 [`options`](#dom-credentialscontainer-create-options-options).

 Arguments for the
 [CredentialsContainer.create(options)](#dom-credentialscontainer-create) method.

 Parameter

 Type

 Nullable

 Optional

 Description

 [`options`]

 [`CredentialCreationOptions`](#dictdef-credentialcreationoptions)

 [✘]

 [✔]

 The options used to create a `Credential`.

[`preventSilentAccess()`]

: When
 [`preventSilentAccess()`](#dom-credentialscontainer-preventsilentaccess) is called, the user agent MUST return the result of
 executing [Prevent Silent
 Access](#abstract-opdef-prevent-silent-access) on the [current settings
 object](https://html.spec.whatwg.org/multipage/webappapis.html#current-settings-object).

 The intent here is a signal from the origin that
 the user has signed out. That is, after a click on a \"Sign out\"
 button, the site updates the user's session info, and calls
 `navigator.credentials.preventSilentAccess()`. This sets the
 [prevent silent access
 flag](#origin-prevent-silent-access-flag), meaning that credentials will not be automagically
 handed back to the page next time the user visits.

 This function was previously called
 `requireUserMediation()` which should be considered deprecated.

When a
[`Navigator`](https://html.spec.whatwg.org/multipage/system-state.html#navigator) object (`navigator`) is created, the user
agent MUST create a new
[`CredentialsContainer`](#credentialscontainer) object, using `navigator`'s [relevant
Realm](https://html.spec.whatwg.org/multipage/webappapis.html#concept-relevant-realm), and associate it with `navigator`.

#### 2.3.1. The `CredentialRequestOptions` Dictionary

In order to retrieve a
[`Credential`](#credential)
via
[`get()`](#dom-credentialscontainer-get), the caller specifies a few parameters in a
[`CredentialRequestOptions`](#dictdef-credentialrequestoptions) object.

 The
[`CredentialRequestOptions`](#dictdef-credentialrequestoptions) dictionary is an extension point. If and when new types
of credentials are introduced that require options, their dictionary
types will be added to the dictionary so they can be passed into the
request. See [§ 8.2 Extension Points](#implementation-extension).

```
dictionary CredentialRequestOptions {
 CredentialMediationRequirement mediation = "optional";
 DOMString uiMode;
 AbortSignal signal;
};
```

[`mediation`], of type [CredentialMediationRequirement](#enumdef-credentialmediationrequirement), defaulting to `"optional"`

: This property specifies the mediation requirements for a given
 credential request. The meaning of each enum value is described
 below in
 [`CredentialMediationRequirement`](#enumdef-credentialmediationrequirement). Processing details are defined in [§ 2.5.1 Request
 a Credential](#algorithm-request).

[`uiMode`], of type [DOMString](https://webidl.spec.whatwg.org/#idl-DOMString)

: This property specifies the user interface mode for a given
 credential request, when the user agent performs [user
 mediation](#user-mediated).
 The meaning of each value is described below in
 [`CredentialUiMode`](#enumdef-credentialuimode). Processing details are defined in [§ 2.5.1 Request
 a Credential](#algorithm-request).

[`signal`], of type [AbortSignal](https://dom.spec.whatwg.org/#abortsignal)

: This property lets the developer abort an ongoing
 [`get()`](#dom-credentialscontainer-get) operation. An aborted operation may complete
 normally (generally if the abort was received after the operation
 finished) or reject with an [abort
 reason](https://dom.spec.whatwg.org/#abortsignal-abort-reason).

Earlier versions of this specification defined a boolean `unmediated`
member. Setting that to `true` had the effect of setting
[`mediation`](#dom-credentialrequestoptions-mediation) to
\"[`silent`](#dom-credentialmediationrequirement-silent)\", and setting it to `false` had the effect of setting
[`mediation`](#dom-credentialrequestoptions-mediation) to
\"[`optional`](#dom-credentialmediationrequirement-optional)\".

`unmediated` should be considered deprecated; new code should instead
rely on
[`mediation`](#dom-credentialrequestoptions-mediation).

The [relevant credential interface
objects] for a given
[`CredentialCreationOptions`](#dictdef-credentialcreationoptions) or
[`CredentialRequestOptions`](#dictdef-credentialrequestoptions) (`options`) is a set of [interface
objects](https://webidl.spec.whatwg.org/#dfn-interface-object), collected as follows:

 This algorithm uses the [Credential Type
Registry](#sctn-cred-type-registry).

1. Let `settings` be the [current settings
 object](https://html.spec.whatwg.org/multipage/webappapis.html#current-settings-object).

2. Let `relevant interface objects` be an
 [empty](https://infra.spec.whatwg.org/#list-empty)
 [set](https://infra.spec.whatwg.org/#ordered-set).

3. [For
 each](https://infra.spec.whatwg.org/#map-iterate) `optionKey` → `optionValue`
 of `options`:

 1. Let `credentialInterfaceObject` be the [Appropriate
 Interface
 Object](#credential-type-registry-appropriate-interface-object) (on `settings`' [global
 object](https://html.spec.whatwg.org/multipage/webappapis.html#concept-settings-object-global)) whose [Options Member
 Identifier](#credential-type-registry-options-member-identifier) is `optionKey`.

 2. Assert: `credentialInterfaceObject`'s
 [`[[type]]`](#dom-credential-type-slot) slot equals the [Credential
 Type](#credential-type-registry-credential-type) whose [Options Member
 Identifier](#credential-type-registry-options-member-identifier) is `optionKey`.

 3. Append `credentialInterfaceObject` to
 `relevant interface objects`.

4. Return `relevant interface objects`.

A given
[`CredentialRequestOptions`](#dictdef-credentialrequestoptions) (`options`) is [matchable *a
priori*] if the
following steps return `true`:

1. For each `interface` in `options`' [relevant
 credential interface
 objects](#credentialrequestoptions-relevant-credential-interface-objects):

 1. If `interface`'s
 [`[[discovery]]`](#dom-credential-discovery-slot) slot's value is not
 \"[`credential store`](#dom-credential-discovery-credential-store)\", return `false`.

2. Return `true`.

 When executing
[`get(options)`](#dom-credentialscontainer-get), we only return credentials without [user
mediation](#user-mediated) if
the provided
[`CredentialRequestOptions`](#dictdef-credentialrequestoptions) is [matchable *a
priori*](#credentialrequestoptions-matchable-a-priori). If any credential types are requested that could
require discovery from some external service (OAuth tokens, security key
authenticators, etc.), then [user
mediation](#user-mediated) will
be required in order to guide the discovery process (by choosing a
federated identity provider, BTLE device, etc).

#### 2.3.2. Mediation Requirements

When making a request via
[`get(options)`](#dom-credentialscontainer-get) or
[`create(options)`](#dom-credentialscontainer-create), developers can set a case-by-case requirement for
[user mediation](#user-mediated) by choosing the appropriate
[`CredentialMediationRequirement`](#enumdef-credentialmediationrequirement) enum value.

 The [§ 5 User Mediation](#user-mediation) section gives
more detail on the concept in general, and its implications on how the
user agent deals with individual requests for a given origin).

```
enum CredentialMediationRequirement {
 "silent",
 "optional",
 "conditional",
 "required"
};
```

[`silent`]

: User mediation is suppressed for the given operation. If the
 operation can be performed without user involvement, wonderful. If
 user involvement is necessary, then the operation will return `null`
 rather than involving the user.

 The intended usage is to support [\"Keep me
 signed-into this site\" scenarios](#example-mediation-silent), where
 a developer may wish to silently obtain credentials if a user should
 be automatically signed in, but to delay bothering the user with a
 sign-in prompt until they actively choose to sign-in.

[`optional`]

: If credentials can be handed over for a given operation without user
 mediation, they will be. If [user mediation is
 required](#origin-requires-user-mediation), then the user agent will involve the user in the
 decision.

 This is the default behavior for
 [`get()`](#dom-credentialscontainer-get), and is intended to serve a case where a developer
 has reasonable confidence that a user expects to start a sign-in
 operation. If a user has just clicked \"sign-in\" for example, then
 they won't be surprised or confused to see a [credential
 chooser](#credential-chooser) if necessary.

[`conditional`]

: For
 [`get()`](#dom-credentialscontainer-get), discovered credentials are presented to the user
 in a non-modal dialog along with an indication of the
 [origin](https://html.spec.whatwg.org/multipage/origin.html#concept-origin) which is requesting credentials. If the user makes
 a gesture outside of the dialog, the dialog closes without resolving
 or rejecting the
 [`Promise`](https://webidl.spec.whatwg.org/#idl-promise) returned by the
 [`get()`](#dom-credentialscontainer-get) method and without causing a user-visible error
 condition. If the user makes a gesture that selects a credential,
 that credential is returned to the caller. The [prevent silent
 access
 flag](#origin-prevent-silent-access-flag) is treated as being `true` regardless of its actual
 value: the
 [`conditional`](#dom-credentialmediationrequirement-conditional) behavior always involves [user
 mediation](#user-mediated)
 of some sort if applicable credentials are discovered.

 If no credentials are discovered, the user agent MAY prompt the user
 to take action in a way that depends on the type of credential (e.g.
 to insert a device containing credentials). Either way, the `get()`
 method MUST NOT resolve immediately with `null` to avoid revealing
 the lack of applicable credentials to the website.

 Websites can only pass
 [`conditional`](#dom-credentialmediationrequirement-conditional) into the
 [`get()`](#dom-credentialscontainer-get) method if all of the [credential interfaces it
 refers
 to](#credentialrequestoptions-relevant-credential-interface-objects) have overridden
 [`isConditionalMediationAvailable()`](#dom-credential-isconditionalmediationavailable) to return a
 [`Promise`](https://webidl.spec.whatwg.org/#idl-promise) that
 [resolves](https://webidl.spec.whatwg.org/#resolve) with `true`.

 For
 [`create()`](#dom-credentialscontainer-create), if a user has previously consented to credential
 creation and the user agent knows it recently mediated an
 authentication, then the `create()` call may resolve without
 additional prominent modal interaction. If the user agent did not
 recently mediate an authentication or does not have consent for
 credential creation, then the call must throw a
 \"[`NotAllowedError`](https://webidl.spec.whatwg.org/#notallowederror)\"
 [`DOMException`](https://webidl.spec.whatwg.org/#idl-DOMException).

[`required`]

: The user agent will not hand over credentials without [user
 mediation](#user-mediated),
 even if the [prevent silent access
 flag](#origin-prevent-silent-access-flag) is unset for an origin.

 This requirement is intended to support
 [reauthentication](#example-mediation-require) or
 [user-switching](#example-mediation-switch) scenarios. Further, the
 requirement is tied to a specific operation, and does not affect the
 [prevent silent access
 flag](#origin-prevent-silent-access-flag) for the origin. To set that flag, developers should
 call
 [`preventSilentAccess()`](#dom-credentialscontainer-preventsilentaccess).

#### 2.3.3. UI Mode

When making a request via
[`get(options)`](#dom-credentialscontainer-get), developers can indicate a desired [user
mediation](#user-mediated) mode
by choosing the appropriate
[`CredentialUiMode`](#enumdef-credentialuimode) enum value.

The UI Mode field has no default value. When unspecified, the
`[[DiscoverFromExternalSource]](origin, options, sameOriginWithAncestors)`
method must consider
[`CredentialMediationRequirement`](#enumdef-credentialmediationrequirement) on its own in order to specify user agent behavior.

 This allows callers to distinguish between different
available forms of [user
mediation](#user-mediated),
when [user mediation](#user-mediated) occurs. Whether or not UI is shown depends on the value
of
[`CredentialMediationRequirement`](#enumdef-credentialmediationrequirement) for the request. Not all values of
[`CredentialUiMode`](#enumdef-credentialuimode) make sense in combination with all values of
[`CredentialMediationRequirement`](#enumdef-credentialmediationrequirement), and the interaction depends on the
`[[DiscoverFromExternalSource]](origin, options, sameOriginWithAncestors)`
methods for credential types that support it.

```
enum CredentialUiMode {
 "immediate"
};
```

[`immediate`]

: On an invocation to
 [`get()`](#dom-credentialscontainer-get), the user agent will either show a modal credential
 selection dialog to the user, or the operation will immediately
 complete without providing credentials.

 This provides the ability for simplified sign-in UI to be shown to
 the user, or else the website can take an alternative action, such
 as showing its own sign-in page or continuing a non-signed-in user
 journey.

 If no credentials are available to be displayed in a credential
 selection dialog, [user
 mediation](#user-mediated)
 will be skipped without, for instance, prompting the user to provide
 a credential.

 This specification does not provide a static method
 similar to
 [`isConditionalMediationAvailable()`](#dom-credential-isconditionalmediationavailable) to detect feature availability for
 [`immediate`](#dom-credentialuimode-immediate). In the future, if this mediation mode is expanded
 to include other credential types, a more general approach to
 feature detection will be needed that can indicate which credential
 types are supported under a given combination of
 [`CredentialMediationRequirement`](#enumdef-credentialmediationrequirement) and
 [`CredentialUiMode`](#enumdef-credentialuimode) values.

##### 2.3.3.1. Examples

MegaCorp, Inc. wishes to
seamlessly sign in users when possible. They can do so by calling
[`get()`](#dom-credentialscontainer-get) for all non-signed in users at some convenient point
while a landing page is loading, passing in a
[`mediation`](#dom-credentialrequestoptions-mediation) member set to
\"[`silent`](#dom-credentialmediationrequirement-silent)\". This ensures that users who have opted-into dropping
the requirements for user mediation (as described in [§ 5.2 Requiring
User Mediation](#user-mediation-requirement)) are signed in, and users
who haven't opted-into such behavior won't be bothered with a confusing
[credential chooser](#credential-chooser) popping up without context:

 window.addEventListener('load', async () => {
 const credentials = await navigator.credentials.get({
 ...,
 mediation: 'silent'
 });
 if (credentials) {
 // Hooray! Let's sign the user in using these credentials!
 }
 });

When a user clicks \"Sign
In\", MegaCorp, Inc. wishes to give them the smoothest possible
experience. If they have [opted-into](#user-mediation-requirement)
signing in without [user
mediation](#user-mediated),
and the user agent can unambiguously choose a credential, great! If not,
a [credential chooser](#credential-chooser) will be presented.

 document.querySelector('#sign-in').addEventListener('click', async () => {
 const credentials = await navigator.credentials.get({
 ...,
 mediation: 'optional'
 });
 if (credentials) {
 // Hooray! Let's sign the user in using these credentials!
 }
 });

 MegaCorp, Inc. could also have left off the
[`mediation`](#dom-credentialrequestoptions-mediation) member entirely, as
\"[`optional`](#dom-credentialmediationrequirement-optional)\" is its default.

MegaCorp, Inc. wishes to
protect a sensitive operation by requiring a user to reauthenticate
before taking action. Even if a user has
[opted-into](#user-mediation-requirement) signing in without [user
mediation](#user-mediated),
MegaCorp, Inc. can ensure that the user agent requires mediation by
calling
[`get()`](#dom-credentialscontainer-get) with a
[`mediation`](#dom-credentialrequestoptions-mediation) member set to
\"[`required`](#dom-credentialmediationrequirement-required)\":

 Depending on the security model of the browser or the
credential type, this may require the user to authenticate themselves in
some way, perhaps by entering a master password, scanning a fingerprint,
etc. before a credential is handed to the website.

 document.querySelector('#important-form').addEventListener('submit', async event => {
 event.preventDefault();
 const credentials = await navigator.credentials.get({
 ...,
 mediation: 'required'
 });
 if (credentials) {
 // Verify that |credentials| enables access before continuing the
 // submission. Otherwise, leave the form unsubmitted.
 }
 });

MegaCorp, Inc. wishes to
support signing into multiple user accounts at once. In order to ensure
that the user gets a chance to select a different credential, MegaCorp,
Inc. can call
[`get()`](#dom-credentialscontainer-get) with a
[`mediation`](#dom-credentialrequestoptions-mediation) member set to
\"[`required`](#dom-credentialmediationrequirement-required)\" in order to ensure that that credentials aren't
returned automatically in response to clicking on an \"Add account\"
button:

 document.querySelector('#switch-button').addEventListener('click', e => {
 var c = await navigator.credentials.get({
 ...,
 mediation: 'required'
 });
 if (c) {
 // Sign the user in using |c|.
 }
 });

### 2.4. The `CredentialCreationOptions` Dictionary

In order to create a
[`Credential`](#credential)
via
[`create()`](#dom-credentialscontainer-create), the caller specifies a few parameters in a
[`CredentialCreationOptions`](#dictdef-credentialcreationoptions) object.

 The
[`CredentialCreationOptions`](#dictdef-credentialcreationoptions) dictionary is an extension point. If and when new types
of credentials are introduced, they will add to the dictionary so they
can be passed into the creation method. See [§ 8.2 Extension
Points](#implementation-extension), and the extensions introduced in
this document: [§ 3.2 The PasswordCredential
Interface](#passwordcredential-interface) and [§ 4.1 The
FederatedCredential Interface](#federatedcredential-interface).

```
dictionary CredentialCreationOptions {
 CredentialMediationRequirement mediation = "optional";
 AbortSignal signal;
};
```

[`signal`], of type [AbortSignal](https://dom.spec.whatwg.org/#abortsignal)

: This property lets the developer abort an ongoing
 [`create()`](#dom-credentialscontainer-create) operation. An aborted operation may complete
 normally (generally if the abort was received after the operation
 finished) or reject with an [abort
 reason](https://dom.spec.whatwg.org/#abortsignal-abort-reason).

### 2.5. Algorithms

#### 2.5.1. Request a `Credential`

The [Request a `Credential`] algorithm accepts a
[`CredentialRequestOptions`](#dictdef-credentialrequestoptions) (`options`), and returns a
[`Promise`](https://webidl.spec.whatwg.org/#idl-promise) that resolves with a
[`Credential`](#credential)
if one can be unambiguously obtained, or with `null` if not.

1. Let `settings` be the [current settings
 object](https://html.spec.whatwg.org/multipage/webappapis.html#current-settings-object).

2. Assert: `settings` is a [secure
 context](https://html.spec.whatwg.org/multipage/webappapis.html#secure-context).

3. Let `document` be `settings`'s [relevant
 global
 object](https://html.spec.whatwg.org/multipage/webappapis.html#concept-relevant-global)'s [associated
 Document](https://html.spec.whatwg.org/multipage/nav-history-apis.html#concept-document-window).

4. If `document` is not [fully
 active](https://html.spec.whatwg.org/multipage/document-sequences.html#fully-active), then return [a promise rejected
 with](https://webidl.spec.whatwg.org/#a-promise-rejected-with) an
 \"[`InvalidStateError`](https://webidl.spec.whatwg.org/#invalidstateerror)\"
 [`DOMException`](https://webidl.spec.whatwg.org/#idl-DOMException).

5. If
 `options``.`[`signal`](#dom-credentialrequestoptions-signal) is
 [aborted](https://dom.spec.whatwg.org/#abortsignal-aborted), then return [a promise rejected
 with](https://webidl.spec.whatwg.org/#a-promise-rejected-with)
 `options``.`[`signal`](#dom-credentialrequestoptions-signal)'s [abort
 reason](https://dom.spec.whatwg.org/#abortsignal-abort-reason).

6. Let `interfaces` be `options`'s [relevant
 credential interface
 objects](#credentialrequestoptions-relevant-credential-interface-objects).

7. If `interfaces` is
 [empty](https://infra.spec.whatwg.org/#list-empty), then return [a promise rejected
 with](https://webidl.spec.whatwg.org/#a-promise-rejected-with) a
 \"[`NotSupportedError`](https://webidl.spec.whatwg.org/#notsupportederror)\"
 [`DOMException`](https://webidl.spec.whatwg.org/#idl-DOMException).

8. [For
 each](https://infra.spec.whatwg.org/#list-iterate) `interface1` of `interfaces`:

 1. Let `type1` be `interface1`'s
 [`[[type]]`](#dom-credential-type-slot).

 2. [For
 each](https://infra.spec.whatwg.org/#list-iterate) `interface2` of
 `interfaces`:

 1. Let `type2` be `interface2`'s
 [`[[type]]`](#dom-credential-type-slot).

 2. If `type1`
 [is](https://infra.spec.whatwg.org/#string-is) `type2`, then continue.

 3. If `type1`'s [types allowed in the same get()
 request](#credential-type-registry-types-allowed-in-the-same-get-request) doesn't
 [contain](https://infra.spec.whatwg.org/#list-contain) `type2`, then return [a promise
 rejected
 with](https://webidl.spec.whatwg.org/#a-promise-rejected-with) a
 \"[`NotSupportedError`](https://webidl.spec.whatwg.org/#notsupportederror)\"
 [`DOMException`](https://webidl.spec.whatwg.org/#idl-DOMException).

 4. If `interface1`'s
 [`[[implicitMediation]]`](#dom-credential-implicitmediation-slot) is not `interface2`'s
 [`[[implicitMediation]]`](#dom-credential-implicitmediation-slot), then return [a promise rejected
 with](https://webidl.spec.whatwg.org/#a-promise-rejected-with) a
 \"[`NotSupportedError`](https://webidl.spec.whatwg.org/#notsupportederror)\"
 [`DOMException`](https://webidl.spec.whatwg.org/#idl-DOMException).

9. Let `origin` be `settings`'
 [origin](https://html.spec.whatwg.org/multipage/webappapis.html#concept-settings-object-origin).

10. [For
 each](https://infra.spec.whatwg.org/#list-iterate) `interface` of `interfaces`:

 1. If instances of `interface` are [origin
 bound](#credential-origin-bound) and `origin` is an [opaque
 origin](https://html.spec.whatwg.org/multipage/browsers.html#concept-origin-opaque), then return [a promise rejected
 with](https://webidl.spec.whatwg.org/#a-promise-rejected-with) a
 \"[`SecurityError`](https://webidl.spec.whatwg.org/#securityerror)\"
 [`DOMException`](https://webidl.spec.whatwg.org/#idl-DOMException).

11. If `interfaces`\[0\]\'s
 [`[[implicitMediation]]`](#dom-credential-implicitmediation-slot) is not `null`:

 1. Set
 `options`\[\"[`mediation`](#dom-credentialrequestoptions-mediation)\"\] to `interfaces`\[0\]\'s
 [`[[implicitMediation]]`](#dom-credential-implicitmediation-slot).

 2. [Remove](https://infra.spec.whatwg.org/#map-remove)
 `options`\[\"[`uiMode`](#dom-credentialrequestoptions-uimode)\"\].

12. [For
 each](https://infra.spec.whatwg.org/#list-iterate) `interface` of `interfaces`:

 1. If
 `options`.[`mediation`](#dom-credentialrequestoptions-mediation) is
 [`conditional`](#dom-credentialmediationrequirement-conditional) and `interface` does not support
 [`conditional`](#dom-credentialmediationrequirement-conditional) [user
 mediation](#user-mediated), return [a promise rejected
 with](https://webidl.spec.whatwg.org/#a-promise-rejected-with) a
 [`TypeError`](https://webidl.spec.whatwg.org/#exceptiondef-typeerror).

 2. If
 `options`.[`uiMode`](#dom-credentialrequestoptions-uimode) is
 [`immediate`](#dom-credentialuimode-immediate) and `interface` does not support
 [`immediate`](#dom-credentialuimode-immediate) [user
 mediation](#user-mediated), return [a promise rejected
 with](https://webidl.spec.whatwg.org/#a-promise-rejected-with) a
 [`TypeError`](https://webidl.spec.whatwg.org/#exceptiondef-typeerror).

 3. If `settings`' [active credential
 types](#active-credential-types)
 [contains](https://infra.spec.whatwg.org/#list-contain) `interface`'s
 [`[[type]]`](#dom-credential-type-slot), return [a promise rejected
 with](https://webidl.spec.whatwg.org/#a-promise-rejected-with) a
 \"[`NotAllowedError`](https://webidl.spec.whatwg.org/#notallowederror)\"
 [`DOMException`](https://webidl.spec.whatwg.org/#idl-DOMException).

13. Let `sameOriginWithAncestors` be `true` if
 `settings` is [same-origin with its
 ancestors](#same-origin-with-its-ancestors), and `false` otherwise.

14. For each `interface` in `options`' [relevant
 credential interface
 objects](#credentialrequestoptions-relevant-credential-interface-objects):

 1. Let `permission` be the `interface`'s
 [`[[type]]`](#dom-credential-type-slot) [Get Permissions
 Policy](#credential-type-registry-get-permissions-policy).

 2. If `permission` is null, continue.

 3. If `document` is **not** [allowed to
 use](https://html.spec.whatwg.org/multipage/iframe-embed-object.html#allowed-to-use) `permission`, return [a promise
 rejected
 with](https://webidl.spec.whatwg.org/#a-promise-rejected-with) a
 \"[`NotAllowedError`](https://webidl.spec.whatwg.org/#notallowederror)\"
 [`DOMException`](https://webidl.spec.whatwg.org/#idl-DOMException).

15. [For
 each](https://infra.spec.whatwg.org/#list-iterate) `interface` of `interfaces`:

 1. [Append](https://infra.spec.whatwg.org/#set-append) `interface`'s
 [`[[type]]`](#dom-credential-type-slot) to `settings`' [active credential
 types](#active-credential-types).

16. Let `p` be [a new
 promise](https://webidl.spec.whatwg.org/#a-new-promise).

17. Run the following steps [in
 parallel](https://html.spec.whatwg.org/multipage/infrastructure.html#in-parallel):

 1. Let `credentials` be the result of [collecting
 `Credential`s from the credential
 store](#abstract-opdef-collect-credentials-from-the-credential-store), given `origin`,
 `options`, and `sameOriginWithAncestors`.

 2. If that threw an
 [exception](https://webidl.spec.whatwg.org/#dfn-exception),
 [reject](https://webidl.spec.whatwg.org/#reject) `p` with the thrown exception and
 skip the remaining steps.

 3. If all of the following statements are true, resolve
 `p` with `credentials`\[0\] and skip the
 remaining steps:

 1. `credentials`'
 [size](https://infra.spec.whatwg.org/#list-size) is 1

 2. `origin` does not [require user
 mediation](#origin-requires-user-mediation)

 3. `options` is [matchable *a
 priori*](#credentialrequestoptions-matchable-a-priori).

 4. `options`.[`mediation`](#dom-credentialrequestoptions-mediation) is not
 \"[`required`](#dom-credentialmediationrequirement-required)\".

 5. `options`.[`mediation`](#dom-credentialrequestoptions-mediation) is not
 \"[`conditional`](#dom-credentialmediationrequirement-conditional)\".

 (#issue-e720ed3b) This might be the wrong model.
 It would be nice to support a site that wished to accept either
 username/passwords or webauthn-style credentials without forcing
 a chooser for those users who use the former, and who wish to
 remain signed in.

 4. If `options`'
 [`mediation`](#dom-credentialrequestoptions-mediation) is
 \"[`silent`](#dom-credentialmediationrequirement-silent)\",
 [resolve](https://webidl.spec.whatwg.org/#resolve) `p` with `null`, and skip the
 remaining steps.

 5. Let `result` be the result of [asking the user to
 choose a
 `Credential`](#abstract-opdef-ask-the-user-to-choose-a-credential), given `options` and
 `credentials`.

 6. If `result` is an [interface
 object](https://webidl.spec.whatwg.org/#dfn-interface-object):

 1. Set `result` to the result of executing
 `result`'s
 [`[[DiscoverFromExternalSource]](origin, options, sameOriginWithAncestors)`](#dom-credential-discoverfromexternalsource-slot), given `origin`,
 `options`, and
 `sameOriginWithAncestors`.

 If that threw an
 [exception](https://webidl.spec.whatwg.org/#dfn-exception):

 1. Let `e` be the thrown
 [exception](https://webidl.spec.whatwg.org/#dfn-exception).

 2. [Queue a
 task](https://html.spec.whatwg.org/multipage/webappapis.html#queue-a-task) on `global`'s [DOM
 manipulation task
 source](https://html.spec.whatwg.org/multipage/webappapis.html#dom-manipulation-task-source) to run the following substeps:

 1. [Reject](https://webidl.spec.whatwg.org/#reject) `p` with `e`.

 3. Terminate these substeps.

 7. Assert: `result` is `null`, or a
 [`Credential`](#credential).

 8. If `result` is a
 [`Credential`](#credential),
 [resolve](https://webidl.spec.whatwg.org/#resolve) `p` with `result`.

 9. If `result` is `null` and
 `options`.[`mediation`](#dom-credentialrequestoptions-mediation) is not
 [`conditional`](#dom-credentialmediationrequirement-conditional),
 [resolve](https://webidl.spec.whatwg.org/#resolve) `p` with `result`.

 if
 `options`.[`mediation`](#dom-credentialrequestoptions-mediation) is
 [`conditional`](#dom-credentialmediationrequirement-conditional) and a `null` credential is discovered, promise
 `p` is not resolved.

18. [React](https://webidl.spec.whatwg.org/#dfn-perform-steps-once-promise-is-settled) to `p`:

 1. For each `interface` in `interfaces`:

 1. [Remove](https://infra.spec.whatwg.org/#list-remove) `interface`'s
 [`[[type]]`](#dom-credential-type-slot) from `settings`' [active
 credential
 types](#active-credential-types).

19. Return `p`.

#### 2.5.2. Collect `Credential`s from the credential store

Given an
[origin](https://html.spec.whatwg.org/multipage/webappapis.html#concept-settings-object-origin) (`origin`), a
[`CredentialRequestOptions`](#dictdef-credentialrequestoptions) (`options`), and a boolean which is `true`
if and only if the calling context is [same-origin with its
ancestors](#same-origin-with-its-ancestors) (`sameOriginWithAncestors`), the user agent
may [collect `Credential`s from the credential
store], returning a set of
[`Credential`](#credential)
objects stored by the user agent locally that match
`options`' filter. If no such
[`Credential`](#credential)
objects are known, the returned set will be empty:

1. Let `possible matches` be an empty set.

2. For each `interface` in `options`' [relevant
 credential interface
 objects](#credentialrequestoptions-relevant-credential-interface-objects):

 1. Let `r` be the result of executing
 `interface`'s
 [`[[CollectFromCredentialStore]](origin, options, sameOriginWithAncestors)`](#dom-credential-collectfromcredentialstore-slot) internal method on `origin`,
 `options`, and `sameOriginWithAncestors`.
 If that threw an
 [exception](https://webidl.spec.whatwg.org/#dfn-exception), rethrow that exception.

 2. Assert: `r` is a list of [interface
 objects](https://webidl.spec.whatwg.org/#dfn-interface-object).

 3. For each `c` in `r`:

 1. [Append](https://infra.spec.whatwg.org/#set-append) `c` to
 `possible matches`.

3. Return `possible matches`.

#### 2.5.3. Store a `Credential`

The [Store a `Credential`] algorithm accepts a
[`Credential`](#credential)
(`credential`), and returns a
[`Promise`](https://webidl.spec.whatwg.org/#idl-promise) which resolves once the object is persisted to the
[credential
store](#concept-credential-store).

1. Let `settings` be the [current settings
 object](https://html.spec.whatwg.org/multipage/webappapis.html#current-settings-object).

2. Assert: `settings` is a [secure
 context](https://html.spec.whatwg.org/multipage/webappapis.html#secure-context).

3. If `settings`'s [relevant global
 object](https://html.spec.whatwg.org/multipage/webappapis.html#concept-relevant-global)'s [associated
 Document](https://html.spec.whatwg.org/multipage/nav-history-apis.html#concept-document-window) is not [fully
 active](https://html.spec.whatwg.org/multipage/document-sequences.html#fully-active), then return [a promise rejected
 with](https://webidl.spec.whatwg.org/#a-promise-rejected-with) an
 \"[`InvalidStateError`](https://webidl.spec.whatwg.org/#invalidstateerror)\"
 [`DOMException`](https://webidl.spec.whatwg.org/#idl-DOMException).

4. If `credential` is [origin
 bound](#credential-origin-bound) and `settings`'
 [origin](https://html.spec.whatwg.org/multipage/webappapis.html#concept-settings-object-origin) is an [opaque
 origin](https://html.spec.whatwg.org/multipage/browsers.html#concept-origin-opaque), return [a promise rejected
 with](https://webidl.spec.whatwg.org/#a-promise-rejected-with) a
 \"[`SecurityError`](https://webidl.spec.whatwg.org/#securityerror)\"
 [`DOMException`](https://webidl.spec.whatwg.org/#idl-DOMException).

5. Let `sameOriginWithAncestors` be `true` if the [current
 settings
 object](https://html.spec.whatwg.org/multipage/webappapis.html#current-settings-object) is [same-origin with its
 ancestors](#same-origin-with-its-ancestors), and `false` otherwise.

6. Let `p` be [a new
 promise](https://webidl.spec.whatwg.org/#a-new-promise).

7. If `settings`' [active credential
 types](#active-credential-types)
 [contains](https://infra.spec.whatwg.org/#list-contain) `credential`'s
 [`[[type]]`](#dom-credential-type-slot), return [a promise rejected
 with](https://webidl.spec.whatwg.org/#a-promise-rejected-with) a
 \"[`NotAllowedError`](https://webidl.spec.whatwg.org/#notallowederror)\"
 [`DOMException`](https://webidl.spec.whatwg.org/#idl-DOMException).

8. [Append](https://infra.spec.whatwg.org/#set-append) `credential`'s
 [`[[type]]`](#dom-credential-type-slot) to `settings`' [active credential
 types](#active-credential-types).

9. Run the following steps [in
 parallel](https://html.spec.whatwg.org/multipage/infrastructure.html#in-parallel):

 1. Execute `credential`'s [interface
 object](https://webidl.spec.whatwg.org/#dfn-interface-object)'s
 [`[[Store]](credential, sameOriginWithAncestors)`](#dom-credential-store-slot) internal method on `credential` and
 `sameOriginWithAncestors`.

 If that threw an
 [exception](https://webidl.spec.whatwg.org/#dfn-exception):

 1. Let `e` be the thrown
 [exception](https://webidl.spec.whatwg.org/#dfn-exception).

 2. [Queue a
 task](https://html.spec.whatwg.org/multipage/webappapis.html#queue-a-task) on `global`'s [DOM manipulation
 task
 source](https://html.spec.whatwg.org/multipage/webappapis.html#dom-manipulation-task-source) to run the following substeps:

 1. [Reject](https://webidl.spec.whatwg.org/#reject) `p` with `e`.

 Otherwise,
 [resolve](https://webidl.spec.whatwg.org/#resolve) `p` with `undefined`.

10. [React](https://webidl.spec.whatwg.org/#dfn-perform-steps-once-promise-is-settled) to `p`:

 1. [Remove](https://infra.spec.whatwg.org/#list-remove) `credential`'s
 [`[[type]]`](#dom-credential-type-slot) from `settings`' [active credential
 types](#active-credential-types).

11. Return `p`.

#### 2.5.4. Create a `Credential`

The [Create a `Credential`] algorithm accepts a
[`CredentialCreationOptions`](#dictdef-credentialcreationoptions) (`options`), and returns a
[`Promise`](https://webidl.spec.whatwg.org/#idl-promise) which resolves with a
[`Credential`](#credential)
if one can be created using the options provided, or `null` if no
[`Credential`](#credential)
can be created. In exceptional circumstances, the
[`Promise`](https://webidl.spec.whatwg.org/#idl-promise) may reject with an appropriate exception:

1. Let `settings` be the [current settings
 object](https://html.spec.whatwg.org/multipage/webappapis.html#current-settings-object).

2. Assert: `settings` is a [secure
 context](https://html.spec.whatwg.org/multipage/webappapis.html#secure-context).

3. Let `global` be `settings`' [global
 object](https://html.spec.whatwg.org/multipage/webappapis.html#concept-settings-object-global).

4. Let `document` be the [relevant global
 object](https://html.spec.whatwg.org/multipage/webappapis.html#concept-relevant-global)'s [associated
 Document](https://html.spec.whatwg.org/multipage/nav-history-apis.html#concept-document-window).

5. If `document` is not [fully
 active](https://html.spec.whatwg.org/multipage/document-sequences.html#fully-active), then return [a promise rejected
 with](https://webidl.spec.whatwg.org/#a-promise-rejected-with) an
 \"[`InvalidStateError`](https://webidl.spec.whatwg.org/#invalidstateerror)\"
 [`DOMException`](https://webidl.spec.whatwg.org/#idl-DOMException).

6. If
 `options``.`[`signal`](#dom-credentialcreationoptions-signal) is
 [aborted](https://dom.spec.whatwg.org/#abortsignal-aborted), then return [a promise rejected
 with](https://webidl.spec.whatwg.org/#a-promise-rejected-with)
 `options``.`[`signal`](#dom-credentialcreationoptions-signal)'s [abort
 reason](https://dom.spec.whatwg.org/#abortsignal-abort-reason).

7. Let `sameOriginWithAncestors` be `true` if the [current
 settings
 object](https://html.spec.whatwg.org/multipage/webappapis.html#current-settings-object) is [same-origin with its
 ancestors](#same-origin-with-its-ancestors), and `false` otherwise.

8. Let `interfaces` be the
 [set](https://infra.spec.whatwg.org/#ordered-set) of `options`' [relevant credential
 interface
 objects](#credentialrequestoptions-relevant-credential-interface-objects).

9. Return [a promise rejected
 with](https://webidl.spec.whatwg.org/#a-promise-rejected-with) a
 \"[`NotSupportedError`](https://webidl.spec.whatwg.org/#notsupportederror)\"
 [`DOMException`](https://webidl.spec.whatwg.org/#idl-DOMException) if any of the following statements are true:

 1. `global` does not have an [associated
 Document](https://html.spec.whatwg.org/multipage/nav-history-apis.html#concept-document-window).

 2. `interfaces` is
 [empty](https://infra.spec.whatwg.org/#list-empty).

 3. `interfaces`'
 [size](https://infra.spec.whatwg.org/#list-size) is greater than 1.

 It may be reasonable at some point in the
 future to loosen this restriction, and allow the user agent to
 help the user choose among one of many potential credential
 types in order to support a \"sign-up\" use case. For the
 moment, though, we're punting on that by restricting the
 dictionary to a single entry.

10. For each `interface` in `interfaces`:

 1. Let `permission` be the `interface`'s
 [`[[type]]`](#dom-credential-type-slot) [Create Permissions
 Policy](#credential-type-registry-create-permissions-policy).

 2. If `permission` is null, continue.

 3. If `document` is **not** [allowed to
 use](https://html.spec.whatwg.org/multipage/iframe-embed-object.html#allowed-to-use) `permission`, return [a promise
 rejected
 with](https://webidl.spec.whatwg.org/#a-promise-rejected-with) a
 \"[`NotAllowedError`](https://webidl.spec.whatwg.org/#notallowederror)\"
 [`DOMException`](https://webidl.spec.whatwg.org/#idl-DOMException).

11. Let `origin` be `settings`'
 [origin](https://html.spec.whatwg.org/multipage/webappapis.html#concept-settings-object-origin).

12. [For
 each](https://infra.spec.whatwg.org/#list-iterate) `interface` of `interfaces`:

 1. If instances of `interface` are [origin
 bound](#credential-origin-bound) and `origin` is an [opaque
 origin](https://html.spec.whatwg.org/multipage/browsers.html#concept-origin-opaque), return [a promise rejected
 with](https://webidl.spec.whatwg.org/#a-promise-rejected-with) a
 \"[`SecurityError`](https://webidl.spec.whatwg.org/#securityerror)\"
 [`DOMException`](https://webidl.spec.whatwg.org/#idl-DOMException).

13. If `interfaces`\[0\]\'s
 [`[[implicitMediation]]`](#dom-credential-implicitmediation-slot) is not `null`:

 1. Set
 `options`\[\"[`mediation`](#dom-credentialcreationoptions-mediation)\"\] to `interfaces`\[0\]\'s
 [`[[implicitMediation]]`](#dom-credential-implicitmediation-slot).

14. Let `type` be `interfaces`\[0\]\'s
 [`[[type]]`](#dom-credential-type-slot).

15. If `settings`' [active credential
 types](#active-credential-types)
 [contains](https://infra.spec.whatwg.org/#list-contain) `type`, return [a promise rejected
 with](https://webidl.spec.whatwg.org/#a-promise-rejected-with) a
 \"[`NotAllowedError`](https://webidl.spec.whatwg.org/#notallowederror)\"
 [`DOMException`](https://webidl.spec.whatwg.org/#idl-DOMException).

16. [Append](https://infra.spec.whatwg.org/#set-append) `type` to `settings`' [active
 credential
 types](#active-credential-types).

17. Let `p` be [a new
 promise](https://webidl.spec.whatwg.org/#a-new-promise).

18. Run the following steps [in
 parallel](https://html.spec.whatwg.org/multipage/infrastructure.html#in-parallel):

 1. Let `r` be the result of executing
 `interfaces`\[0\]\'s
 [`[[Create]](origin, options, sameOriginWithAncestors)`](#dom-credential-create-slot) internal method on `origin`,
 `options`, and `sameOriginWithAncestors`.

 If that threw an
 [exception](https://webidl.spec.whatwg.org/#dfn-exception):

 1. Let `e` be the thrown
 [exception](https://webidl.spec.whatwg.org/#dfn-exception).

 2. [Queue a
 task](https://html.spec.whatwg.org/multipage/webappapis.html#queue-a-task) on `global`'s [DOM manipulation
 task
 source](https://html.spec.whatwg.org/multipage/webappapis.html#dom-manipulation-task-source) to run the following substeps:

 1. [Reject](https://webidl.spec.whatwg.org/#reject) `p` with `e`.

 3. Terminate these substeps.

 2. If `r` is a
 [`Credential`](#credential) or `null`,
 [resolve](https://webidl.spec.whatwg.org/#resolve) `p` with `r`, and
 terminate these substeps.

 3. Assert: `r` is an algorithm (as defined in [§ 2.2.1.4
 \[\[Create\]\] internal method](#algorithm-create-cred)).

 4. [Queue a
 task](https://html.spec.whatwg.org/multipage/webappapis.html#queue-a-task) on `global`'s [DOM manipulation task
 source](https://html.spec.whatwg.org/multipage/webappapis.html#dom-manipulation-task-source) to run the following substeps:

 1. [Resolve](https://webidl.spec.whatwg.org/#resolve) `p` with the result of
 [promise-calling](https://www.w3.org/2001/tag/doc/promises-guide#should-promise-call) `r` given `global`.

19. [React](https://webidl.spec.whatwg.org/#dfn-perform-steps-once-promise-is-settled) to `p`:

 1. [Remove](https://infra.spec.whatwg.org/#list-remove) `type` from `settings`'
 [active credential
 types](#active-credential-types).

20. Return `p`.

#### 2.5.5. Prevent Silent Access

The [Prevent Silent Access] algorithm accepts an
[environment settings
object](https://html.spec.whatwg.org/multipage/webappapis.html#environment-settings-object) (`settings`), and returns a
[`Promise`](https://webidl.spec.whatwg.org/#idl-promise) which resolves once the `prevent silent access` flag is
persisted to the [credential
store](#concept-credential-store).

1. Let `origin` be `settings`'
 [origin](https://html.spec.whatwg.org/multipage/webappapis.html#concept-settings-object-origin).

2. If `settings`'s [relevant global
 object](https://html.spec.whatwg.org/multipage/webappapis.html#concept-relevant-global)'s [associated
 Document](https://html.spec.whatwg.org/multipage/nav-history-apis.html#concept-document-window) is not [fully
 active](https://html.spec.whatwg.org/multipage/document-sequences.html#fully-active), then return [a promise rejected
 with](https://webidl.spec.whatwg.org/#a-promise-rejected-with) an
 \"[`InvalidStateError`](https://webidl.spec.whatwg.org/#invalidstateerror)\"
 [`DOMException`](https://webidl.spec.whatwg.org/#idl-DOMException).

3. Let `p` be [a new
 promise](https://webidl.spec.whatwg.org/#a-new-promise).

4. Run the following seps [in
 parallel](https://html.spec.whatwg.org/multipage/infrastructure.html#in-parallel):

 1. Set `origin`'s [prevent silent access
 flag](#origin-prevent-silent-access-flag) in the [credential
 store](#concept-credential-store).

 2. [Resolve](https://webidl.spec.whatwg.org/#resolve) `p` with `undefined`.

5. Return `p`.

## 3. Password Credentials

For good or for ill, many websites rely on username/password pairs as an
authentication mechanism. The
[`PasswordCredential`](#passwordcredential) interface is a
[credential](#concept-credential) meant to enable this use case, storing both a username
and password, as well as metadata that can help a user choose the right
account from within a [credential
chooser](#credential-chooser).

### 3.1. Examples

#### 3.1.1. Password-based Sign-in

MegaCorp, Inc. supports passwords, and
can use
[`navigator.credentials.get()`](#dom-credentialscontainer-get) to obtain username/password pairs from a user's
[credential
store](#concept-credential-store):

 navigator.credentials
 .get({ 'password': true })
 .then(credential => {
 if (!credential) {
 // The user either doesn't have credentials for this site, or
 // refused to share them. Insert some code here to fall back to
 // a basic login form.
 return;
 }
 if (credential.type == 'password') {
 var form = new FormData();
 form.append('username_field', credential.id);
 form.append('password_field', credential.password);
 var opt = {
 method: 'POST',
 body: form,
 credentials: 'include' // Send cookies.
 };
 fetch('https://example.com/loginEndpoint', opt)
 .then(function (response) {
 if (/* |response| indicates a successful login */) {
 // Record that the credential was effective. See note below.
 navigator.credentials.store(credential);
 // Notify the user that sign-in succeeded! Do amazing, signed-in things!
 // Maybe navigate to a landing page via location.href =
 // '/signed-in-experience'?
 } else {
 // Insert some code here to fall back to a basic login form.
 }
 });
 }
 });

Alternatively, the website could just copy the credential data into a
[`form`](https://html.spec.whatwg.org/multipage/forms.html#the-form-element) and call
[`submit()`](https://html.spec.whatwg.org/multipage/forms.html#dom-form-submit) on the form:

 navigator.credentials
 .get({ 'password': true })
 .then(credential => {
 if (!credential) {
 return; // as above...
 }
 if (credential.type === 'password') {
 document.querySelector('input[name=username_field]').value =
 credential.id;
 document.querySelector('input[name=password_field]').value =
 credential.password;
 document.getElementById('myform').submit();
 }
 });

Note that the former method is much preferred, as it contains an
explicit call to
[`store()`](#dom-credentialscontainer-store) and saves the credentials. The
[`form`](https://html.spec.whatwg.org/multipage/forms.html#the-form-element) based mechanism relies on form submission, which
navigates the browsing context, making it difficult to ensure that
[`store()`](#dom-credentialscontainer-store) is called after successful sign-in.

 The [credential
chooser](#credential-chooser) presented by the user agent could allow the user to
choose credentials that aren't actually stored for the current origin.
For instance, it might offer up credentials from `https://m.example.com`
when signing into `https://www.example.com` (as described in [§ 6.1
Cross-domain credential access](#security-credential-access)), or it
might allow a user to create a new credential on the fly. Developers can
deal gracefully with this uncertainty by calling
[`store()`](#dom-credentialscontainer-store) every time credentials are successfully used, even
right after credentials have been retrieved from
[`get()`](#dom-credentialscontainer-get): if the credentials aren't yet stored for the origin,
the user will be given the opportunity to do so. If they are stored, the
user won't be prompted.

#### 3.1.2. Post-sign-in Confirmation

To ensure that users are offered to store new credentials after a
successful sign-in, they can to be passed to
[`store()`](#dom-credentialscontainer-store).

If a user is signed in by submitting
the credentials to a sign-in endpoint via
[`fetch()`](https://fetch.spec.whatwg.org/#dom-global-fetch), we can check the response to determine whether
the user was signed in successfully, and notify the user agent
accordingly. Given a sign-in form like the following:

 <form action="https://example.com/login" method="POST" id="theForm">
 <label for="username">Username</label>
 <input type="text" id="username" name="username" autocomplete="username">
 <label for="password">Password</label>
 <input type="password" id="password" name="password" autocomplete="current-password">
 <input type="submit">
 </form>

Then the developer can handle the form submission with something like
the following handler:

 document.querySelector('#theForm').addEventListener('submit', e => {
 if (window.PasswordCredential) {
 e.preventDefault();

 // Construct a new PasswordCredential from the HTMLFormElement
 // that fired the "submit" event: this will suck up the values of the fields
 // labeled with "username" and "current-password" autocomplete
 // attributes:
 var c = new PasswordCredential(e.target);

 // Fetch the form's action URL, passing that new credential object in
 // as a FormData object. If the response indicates success, tell the user agent
 // so it can ask the user to store the password for future use:
 var opt = {
 method: 'POST',
 body: new FormData(e.target),
 credentials: 'include' // Send cookies.
 };
 fetch(e.target.action, opt).then(r => {
 if (/* |r| is a "successful" Response */)
 navigator.credentials.store(c);
 });
 }
 });

#### 3.1.3. Change Password

This same storage mechanism can be reused for \"password change\" with
no modifications: if the user changes their credentials, the website can
notify the user agent that they've successfully signed in with new
credentials. The user agent can then update the credentials it stores:

MegaCorp Inc. allows users to change
their passwords by POSTing data to a backend server asynchronously.
After doing so successfully, they can update the user's credentials by
calling
[`store()`](#dom-credentialscontainer-store) with the new information.

Given a password change form like the following:

 <form action="https://example.com/changePassword" method="POST" id="theForm">
 <input type="hidden" name="username" autocomplete="username" value="user">
 <label for="password">New Password</label>
 <input type="password" id="password" name="password" autocomplete="new-password">
 <input type="submit">
 </form>

The developer can handle the form submission with something like the
following:

 document.querySelector('#theForm').addEventListener('submit', e => {
 if (window.PasswordCredential) {
 e.preventDefault();

 // Construct a new PasswordCredential from the HTMLFormElement
 // that fired the "submit" event: this will suck up the values of the fields
 // labeled with "username" and "new-password" autocomplete
 // attributes:
 var c = new PasswordCredential(e.target);

 // Fetch the form's action URL, passing that new credential object in
 // as a FormData object. If the response indicates success, tell the user agent
 // so it can ask the user to store the password for future use:
 var opt = {
 method: 'POST',
 body: new FormData(e.target),
 credentials: 'include' // Send cookies.
 };
 fetch(e.target.action, opt).then(r => {
 if (/* |r| is a "successful" Response */)
 navigator.credentials.store(c);
 });
 }
 });

### 3.2. The `PasswordCredential` Interface

```
[Exposed=Window,
 SecureContext]
interface PasswordCredential : Credential {
 constructor(HTMLFormElement form);
 constructor(PasswordCredentialData data);
 readonly attribute USVString password;
};
PasswordCredential includes CredentialUserData;

partial dictionary CredentialRequestOptions {
 boolean password = false;
};
```

[`password`], of type [USVString](https://webidl.spec.whatwg.org/#idl-USVString), readonly

: This attribute represents the password of the credential.

[`[[type]]`](#dom-credential-type-slot)

: The
 [`PasswordCredential`](#passwordcredential) [interface
 object](https://webidl.spec.whatwg.org/#dfn-interface-object) has an internal slot named `[[type]]` whose value
 is \"[`password`]\".

[`[[discovery]]`](#dom-credential-discovery-slot)

: The
 [`PasswordCredential`](#passwordcredential) [interface
 object](https://webidl.spec.whatwg.org/#dfn-interface-object) has an internal slot named `[[discovery]]` whose
 value is
 \"[`credential store`](#dom-credential-discovery-credential-store)\".

[`PasswordCredential(form)`]

: This constructor accepts an
 [`HTMLFormElement`](https://html.spec.whatwg.org/multipage/forms.html#htmlformelement) (`form`), and runs the following steps:

 1. Let `origin` be the [current settings
 object](https://html.spec.whatwg.org/multipage/webappapis.html#current-settings-object)'s
 [origin](https://html.spec.whatwg.org/multipage/webappapis.html#concept-settings-object-origin).

 2. Let `r` be the result of executing [Create a
 `PasswordCredential` from an
 `HTMLFormElement`](#abstract-opdef-create-a-passwordcredential-from-an-htmlformelement) given `form` and
 `origin`.

 3. If `r` is an
 [exception](https://webidl.spec.whatwg.org/#dfn-exception),
 [throw](https://webidl.spec.whatwg.org/#dfn-throw) `r`.

 Otherwise, return `r`.

[`PasswordCredential(data)`]

: This constructor accepts a
 [`PasswordCredentialData`](#dictdef-passwordcredentialdata) (`data`), and runs the following steps:

 1. Let `r` be the result of executing [Create a
 `PasswordCredential` from
 `PasswordCredentialData`](#abstract-opdef-create-a-passwordcredential-from-passwordcredentialdata) on `data`.

 2. If `r` is an
 [exception](https://webidl.spec.whatwg.org/#dfn-exception),
 [throw](https://webidl.spec.whatwg.org/#dfn-throw) `r`.

 Otherwise, return `r`.

[`PasswordCredential`](#passwordcredential) objects can be created via
[`navigator.credentials.create()`](#dom-credentialscontainer-create) either explicitly by passing in a
[`PasswordCredentialData`](#dictdef-passwordcredentialdata) dictionary, or based on the contents of an
[`HTMLFormElement`](https://html.spec.whatwg.org/multipage/forms.html#htmlformelement)'s [submittable
elements](https://html.spec.whatwg.org/multipage/forms.html#category-submit).

```
dictionary PasswordCredentialData : CredentialData {
 USVString name;
 USVString iconURL;
 required USVString origin;
 required USVString password;
};

typedef (PasswordCredentialData or HTMLFormElement) PasswordCredentialInit;

partial dictionary CredentialCreationOptions {
 PasswordCredentialInit password;
};
```

[`PasswordCredential`](#passwordcredential) objects are [origin
bound](#credential-origin-bound).

[`PasswordCredential`](#passwordcredential)'s [interface
object](https://webidl.spec.whatwg.org/#dfn-interface-object) inherits
[`Credential`](#credential)'s implementation of
[`[[DiscoverFromExternalSource]](origin, options, sameOriginWithAncestors)`](#dom-credential-discoverfromexternalsource-slot), and defines its own implementation of
[`[[CollectFromCredentialStore]](origin, options, sameOriginWithAncestors)`](#dom-passwordcredential-collectfromcredentialstore-slot),
[`[[Create]](origin, options, sameOriginWithAncestors)`](#dom-passwordcredential-create-slot), and
[`[[Store]](credential, sameOriginWithAncestors)`](#dom-passwordcredential-store-slot).

### 3.3. Algorithms

#### [3.3.1. ][ `PasswordCredential`'s `[[CollectFromCredentialStore]](origin, options, sameOriginWithAncestors)` ]
[`[[CollectFromCredentialStore]](origin, options, sameOriginWithAncestors)`] is called with an
[origin](https://html.spec.whatwg.org/multipage/origin.html#concept-origin) (`origin`), a
[`CredentialRequestOptions`](#dictdef-credentialrequestoptions) (`options`), and a boolean which is `true`
if and only if the calling context is [same-origin with its
ancestors](#same-origin-with-its-ancestors) (`sameOriginWithAncestors`). The algorithm
returns a set of [`Credential`](#credential) objects from the [credential
store](#concept-credential-store). If no matching
[`Credential`](#credential)
objects are available, the returned set will be empty.

The algorithm will throw a `NotAllowedError` if
`sameOriginWithAncestors` is not `true`.

1. Assert:
 `options`\[\"[`password`](#dom-credentialrequestoptions-password)\"\]
 [exists](https://infra.spec.whatwg.org/#map-exists).

2. If `sameOriginWithAncestors` is `false`, throw a
 \"[`NotAllowedError`](https://webidl.spec.whatwg.org/#notallowederror)\"
 [`DOMException`](https://webidl.spec.whatwg.org/#idl-DOMException).

 This restriction aims to address the concern raised
 in [§ 6.4 Origin Confusion](#security-origin-confusion).

3. Return the empty set if
 `options`\[\"[`password`](#dom-credentialrequestoptions-password)\"\] is not `true`.

4. Return the result of
 [retrieving](#abstract-opdef-credential-store-retrieve-a-list-of-credentials) credentials from the [credential
 store](#concept-credential-store) that match the following filter:

 1. The credential is a
 [`PasswordCredential`](#passwordcredential)

 2. The credential's
 [`[[origin]]`](#dom-credential-origin-slot) is the [same
 origin](https://html.spec.whatwg.org/multipage/browsers.html#same-origin) as `origin`.

#### [3.3.2. ][ `PasswordCredential`'s `[[Create]](origin, options, sameOriginWithAncestors)` ]
[`[[Create]](origin, options, sameOriginWithAncestors)`] is called with an
[origin](https://html.spec.whatwg.org/multipage/origin.html#concept-origin) (`origin`), a
[`CredentialCreationOptions`](#dictdef-credentialcreationoptions) (`options`), and a boolean which is `true`
if and only if the calling context is [same-origin with its
ancestors](#same-origin-with-its-ancestors) (`sameOriginWithAncestors`). The algorithm
returns a
[`PasswordCredential`](#passwordcredential) if one can be created, `null` otherwise. The
[`CredentialCreationOptions`](#dictdef-credentialcreationoptions) dictionary must have a `password` member which holds
either an
[`HTMLFormElement`](https://html.spec.whatwg.org/multipage/forms.html#htmlformelement) or a
[`PasswordCredentialData`](#dictdef-passwordcredentialdata). If that member's value cannot be used to create a
[`PasswordCredential`](#passwordcredential), this algorithm will throw a
[`TypeError`](https://webidl.spec.whatwg.org/#exceptiondef-typeerror)
[exception](https://webidl.spec.whatwg.org/#dfn-exception).

1. Assert:
 `options`\[\"[`password`](#dom-credentialcreationoptions-password)\"\]
 [exists](https://infra.spec.whatwg.org/#map-exists), and `sameOriginWithAncestors` is
 unused.

2. If
 `options`\[\"[`password`](#dom-credentialcreationoptions-password)\"\] is an
 [`HTMLFormElement`](https://html.spec.whatwg.org/multipage/forms.html#htmlformelement), return the result of executing [Create a
 `PasswordCredential` from an
 `HTMLFormElement`](#abstract-opdef-create-a-passwordcredential-from-an-htmlformelement) given
 `options`\[\"[`password`](#dom-credentialcreationoptions-password)\"\] and `origin`. Rethrow any
 exceptions.

3. If
 `options`\[\"[`password`](#dom-credentialcreationoptions-password)\"\] is a
 [`PasswordCredentialData`](#dictdef-passwordcredentialdata), return the result of executing [Create a
 `PasswordCredential` from
 `PasswordCredentialData`](#abstract-opdef-create-a-passwordcredential-from-passwordcredentialdata) given
 `options`\[\"[`password`](#dom-credentialcreationoptions-password)\"\]. Rethrow any exceptions.

4. Throw a
 [`TypeError`](https://webidl.spec.whatwg.org/#exceptiondef-typeerror)
 [exception](https://webidl.spec.whatwg.org/#dfn-exception).

#### [3.3.3. ][ `PasswordCredential`'s `[[Store]](credential, sameOriginWithAncestors)` ]
[`[[Store]](credential, sameOriginWithAncestors)`] is called with a
[`PasswordCredential`](#passwordcredential) (`credential`), and a boolean which is
`true` if and only if the calling context is [same-origin with its
ancestors](#same-origin-with-its-ancestors) (`sameOriginWithAncestors`). The algorithm
returns `undefined` once `credential` is persisted to the
[credential
store](#concept-credential-store).

The algorithm will return a `NotAllowedError` if
`sameOriginWithAncestors` is not `true`.

1. Throw a
 \"[`NotAllowedError`](https://webidl.spec.whatwg.org/#notallowederror)\"
 [`DOMException`](https://webidl.spec.whatwg.org/#idl-DOMException) without altering the user agent's [credential
 store](#concept-credential-store) if `sameOriginWithAncestors` is `false`.

 This restriction aims to address the concern raised
 in [§ 6.4 Origin Confusion](#security-origin-confusion).

2. If the user agent's [credential
 store](#concept-credential-store) contains a
 [`PasswordCredential`](#passwordcredential) (`stored`) whose
 [`id`](#dom-credential-id) attribute is `credential`'s
 [`id`](#dom-credential-id) and whose
 [`[[origin]]`](#dom-credential-origin-slot) slot is the [same
 origin](https://html.spec.whatwg.org/multipage/browsers.html#same-origin) as `credential`'s
 [`[[origin]]`](#dom-credential-origin-slot), then:

 1. If the user grants permission to update credentials (as
 discussed when defining [user
 mediation](#user-mediated)), then:

 1. Set `stored`'s
 [`password`](#dom-passwordcredential-password) to
 `credential`'s
 [`password`](#dom-passwordcredential-password).

 2. Set `stored`'s
 [`name`](#dom-credentialuserdata-name) to `credential`'s
 [`name`](#dom-credentialuserdata-name).

 3. Set `stored`'s
 [`iconURL`](#dom-credentialuserdata-iconurl) to `credential`'s
 [`iconURL`](#dom-credentialuserdata-iconurl).

 Otherwise, if the user grants permission to store credentials (as
 discussed when defining [user
 mediation](#user-mediated), then:

 1. Store a
 [`PasswordCredential`](#passwordcredential) in the [credential
 store](#concept-credential-store) with the following properties:

 [`id`](#dom-credential-id)

 : `credential`'s
 [`id`](#dom-credential-id)

 [`name`](#dom-credentialuserdata-name),

 : `credential`'s
 [`name`](#dom-credentialuserdata-name)

 [`iconURL`](#dom-credentialuserdata-iconurl)

 : `credential`'s
 [`iconURL`](#dom-credentialuserdata-iconurl)

 [`[[origin]]`](#dom-credential-origin-slot)

 : `credential`'s
 [`[[origin]]`](#dom-credential-origin-slot)

 [`password`](#dom-passwordcredential-password)

 : `credential`'s
 [`password`](#dom-passwordcredential-password)

#### 3.3.4. Create a `PasswordCredential` from an `HTMLFormElement`

To [Create a `PasswordCredential` from an
`HTMLFormElement`], given an
[`HTMLFormElement`](https://html.spec.whatwg.org/multipage/forms.html#htmlformelement) (`form`) and an
[origin](https://html.spec.whatwg.org/multipage/origin.html#concept-origin) (`origin`), run these steps.

 [§ 3.1.2 Post-sign-in
Confirmation](#examples-post-signin) and [§ 3.1.3 Change
Password](#examples-change-password) provide examples of the intended
usage.

1. Let `data` be a new
 [`PasswordCredentialData`](#dictdef-passwordcredentialdata) dictionary.

2. Set `data`'s
 [`origin`](#dom-passwordcredentialdata-origin) member's value to `origin`'s value.

3. Let `formData` be the result of executing the
 [`FormData`](https://xhr.spec.whatwg.org/#interface-formdata) constructor on `form`.

4. Let `elements` be a list of all the [submittable
 elements](https://html.spec.whatwg.org/multipage/forms.html#category-submit) whose [form
 owner](https://html.spec.whatwg.org/multipage/form-control-infrastructure.html#form-owner) is `form`, in [tree
 order](https://dom.spec.whatwg.org/#concept-tree-order).

5. Let `newPasswordObserved` be `false`.

6. For each `field` in `elements`, run the
 following steps:

 1. If `field` does not have an
 [`autocomplete`](https://html.spec.whatwg.org/multipage/forms.html#attr-fe-autocomplete) attribute, then skip to the next
 `field`.

 2. Let `name` be the value of `field`'s
 [`name`](https://html.spec.whatwg.org/multipage/forms.html#attr-fe-name) attribute.

 3. If `formData`'s
 [`has()`](https://xhr.spec.whatwg.org/#dom-formdata-has) method returns `false` when executed on
 `name`, then skip to the next `field`.

 4. If `field`'s
 [`autocomplete`](https://html.spec.whatwg.org/multipage/forms.html#attr-fe-autocomplete) attribute's value contains one or more
 [autofill detail
 tokens](https://html.spec.whatwg.org/multipage/form-control-infrastructure.html#autofill-detail-tokens) (`tokens`), then:

 1. For each `token` in `tokens`:

 1. If `token` is an [ASCII
 case-insensitive](https://infra.spec.whatwg.org/#ascii-case-insensitive) match for one of the following strings,
 run the associated steps:

 \"[`new-password`](https://html.spec.whatwg.org/multipage/forms.html#attr-fe-autocomplete-new-password)\"

 : Set `data`'s
 [`password`](#dom-passwordcredentialdata-password) member's value to the result of
 executing `formData`'s
 [`get()`](https://xhr.spec.whatwg.org/#dom-formdata-get) method on `name`, and
 `newPasswordObserved` to `true`.

 \"[`current-password`](https://html.spec.whatwg.org/multipage/forms.html#attr-fe-autocomplete-current-password)\"

 : If `newPasswordObserved` is `false`, set
 `data`'s
 [`password`](#dom-passwordcredentialdata-password) member's value to the result of
 executing `formData`'s
 [`get()`](https://xhr.spec.whatwg.org/#dom-formdata-get) method on `name`.

 By checking that
 `newPasswordObserved` is `false`,
 `new-password` fields take precedence over
 `current-password` fields.

 \"[`photo`](https://html.spec.whatwg.org/multipage/forms.html#attr-fe-autocomplete-photo)\"

 : Set `data`'s
 [`iconURL`](#dom-credentialuserdata-iconurl) member's value to the result of
 executing `formData`'s
 [`get()`](https://xhr.spec.whatwg.org/#dom-formdata-get) method on `name`.

 \"[`name`](https://html.spec.whatwg.org/multipage/forms.html#attr-fe-autocomplete-name)\"\
 \"[`nickname`](https://html.spec.whatwg.org/multipage/forms.html#attr-fe-autocomplete-nickname)\"

 : Set `data`'s
 [`name`](#dom-credentialuserdata-name) member's value to the result of
 executing `formData`'s
 [`get()`](https://xhr.spec.whatwg.org/#dom-formdata-get) method on `name`.

 \"[`username`](https://html.spec.whatwg.org/multipage/forms.html#attr-fe-autocomplete-username)\"

 : Set `data`'s
 [`id`](#dom-credentialdata-id) member's value to the result of
 executing `formData`'s
 [`get()`](https://xhr.spec.whatwg.org/#dom-formdata-get) method on `name`.

7. Let `c` be the result of executing [Create a
 `PasswordCredential` from
 `PasswordCredentialData`](#abstract-opdef-create-a-passwordcredential-from-passwordcredentialdata) on `data`. If that threw an
 [exception](https://webidl.spec.whatwg.org/#dfn-exception), rethrow that exception.

8. Assert: `c` is a
 [`PasswordCredential`](#passwordcredential).

9. Return `c`.

#### 3.3.5. Create a `PasswordCredential` from `PasswordCredentialData`

To [Create a `PasswordCredential` from
`PasswordCredentialData`], given an
[`PasswordCredentialData`](#dictdef-passwordcredentialdata) (`data`), run these steps.

1. Let `c` be a new
 [`PasswordCredential`](#passwordcredential) object.

2. If any of the following are the empty string, throw a
 [`TypeError`](https://webidl.spec.whatwg.org/#exceptiondef-typeerror)
 [exception](https://webidl.spec.whatwg.org/#dfn-exception):

 - `data`'s
 [`id`](#dom-credentialdata-id) member's value

 - `data`'s
 [`origin`](#dom-passwordcredentialdata-origin) member's value

 - `data`'s
 [`password`](#dom-passwordcredentialdata-password) member's value

3. Set `c`'s properties as follows:

 [`password`](#dom-passwordcredential-password)

 : `data`'s
 [`password`](#dom-passwordcredentialdata-password) member's value

 [`id`](#dom-credential-id)

 : `data`'s
 [`id`](#dom-credentialdata-id) member's value

 [`iconURL`](#dom-credentialuserdata-iconurl)

 : `data`'s
 [`iconURL`](#dom-passwordcredentialdata-iconurl) member's value

 [`name`](#dom-credentialuserdata-name)

 : `data`'s
 [`name`](#dom-passwordcredentialdata-name) member's value

 [`[[origin]]`](#dom-credential-origin-slot)

 : `data`'s
 [`origin`](#dom-passwordcredentialdata-origin) member's value.

4. Return `c`.

#### 3.3.6. `CredentialRequestOptions` Matching for `PasswordCredential`

Given a
[`CredentialRequestOptions`](#dictdef-credentialrequestoptions) (`options`), the following algorithm returns
\"`Matches`\" if the
[`PasswordCredential`](#passwordcredential) should be available as a response to a
[`get()`](#dom-credentialscontainer-get) request, and \"`Does Not Match`\" otherwise.

1. If `options` has a
 [`password`](#dom-credentialrequestoptions-password) member whose value is `true`, then return
 \"`Matches`\".

2. Return \"`Does Not Match`\".

## 4. Federated Credentials

### 4.1. The `FederatedCredential` Interface

```
[Exposed=Window,
 SecureContext]
interface FederatedCredential : Credential {
 constructor(FederatedCredentialInit data);
 readonly attribute USVString provider;
 readonly attribute DOMString? protocol;
};
FederatedCredential includes CredentialUserData;

dictionary FederatedCredentialRequestOptions {
 sequence<USVString> providers;
 sequence<DOMString> protocols;
};

partial dictionary CredentialRequestOptions {
 FederatedCredentialRequestOptions federated;
};
```

[`provider`], of type [USVString](https://webidl.spec.whatwg.org/#idl-USVString), readonly

: The credential's federated identity provider. See [§ 4.1.1
 Identifying Providers](#provider-identification) for details
 regarding valid formats.

[`protocol`], of type [DOMString](https://webidl.spec.whatwg.org/#idl-DOMString), readonly, nullable

: The credential's federated identity provider's protocol (e.g.
 \"`openidconnect`\"). If the value is `null`, then the protocol can
 be inferred from the
 [`provider`](#dom-federatedcredential-provider).

[`[[type]]`](#dom-credential-type-slot)

: The
 [`FederatedCredential`](#federatedcredential) [interface
 object](https://webidl.spec.whatwg.org/#dfn-interface-object) has an internal slot named `[[type]]` whose value
 is \"[`federated`]\".

[`[[discovery]]`](#dom-credential-discovery-slot)

: The
 [`FederatedCredential`](#federatedcredential) [interface
 object](https://webidl.spec.whatwg.org/#dfn-interface-object) has an internal slot named `[[discovery]]` whose
 value is
 \"[`credential store`](#dom-credential-discovery-credential-store)\".

[`FederatedCredential(data)`]

: This constructor accepts a
 [`FederatedCredentialInit`](#dictdef-federatedcredentialinit) (`data`), and runs the following steps:

 1. Let `r` be the result of executing [Create a
 `FederatedCredential` from
 `FederatedCredentialInit`](#abstract-opdef-create-a-federatedcredential-from-federatedcredentialinit) on `data`. If that threw an
 [exception](https://webidl.spec.whatwg.org/#dfn-exception), rethrow that exception.

 2. Return `r`.

[`FederatedCredential`](#federatedcredential) objects can be created by passing a
[`FederatedCredentialInit`](#dictdef-federatedcredentialinit) dictionary into
[`navigator.credentials.create()`](#dom-credentialscontainer-create).

```
dictionary FederatedCredentialInit : CredentialData {
 USVString name;
 USVString iconURL;
 required USVString origin;
 required USVString provider;
 DOMString protocol;
};

partial dictionary CredentialCreationOptions {
 FederatedCredentialInit federated;
};
```

[`FederatedCredential`](#federatedcredential) objects are [origin
bound](#credential-origin-bound).

[`FederatedCredential`](#federatedcredential)'s [interface
object](https://webidl.spec.whatwg.org/#dfn-interface-object) inherits
[`Credential`](#credential)'s implementation of
[`[[DiscoverFromExternalSource]](origin, options, sameOriginWithAncestors)`](#dom-credential-discoverfromexternalsource-slot), and defines its own implementation of
[`[[CollectFromCredentialStore]](origin, options, sameOriginWithAncestors)`](#dom-federatedcredential-collectfromcredentialstore-slot),
[`[[Create]](origin, options, sameOriginWithAncestors)`](#dom-federatedcredential-create-slot), and
[`[[Store]](credential, sameOriginWithAncestors)`](#dom-federatedcredential-store-slot).

 If, in the future, we teach the user agent to obtain
authentication tokens on a user's behalf, we could do so by building an
implementation of
`[[DiscoverFromExternalSource]](origin, options, sameOriginWithAncestors)`.

#### 4.1.1. Identifying Providers

Every site should use the same identifier when referring to a specific
federated identity provider. For example, [Facebook
Login](https://developers.facebook.com/docs/facebook-login/v2.0)
shouldn't be referred to as \"Facebook\" and \"Facebook Login\" and
\"FB\" and \"FBL\" and \"Facebook.com\" and so on. It should have a
canonical identifier which everyone can make use of, as consistent
identification makes it possible for user agents to be helpful.

For consistency, federations passed into the APIs defined in this
document (e.g.
[`FederatedCredentialRequestOptions`](#dictdef-federatedcredentialrequestoptions)'s
[`providers`](#dom-federatedcredentialrequestoptions-providers) array, or
[`FederatedCredential`](#federatedcredential)'s
[`provider`](#dom-federatedcredential-provider) property) MUST be identified by the [ASCII
serialization](https://html.spec.whatwg.org/multipage/browsers.html#ascii-serialisation-of-an-origin) of the origin the provider uses for sign in. That is,
Facebook would be represented by `https://www.facebook.com` and Google
by `https://accounts.google.com`.

This serialization of an
[origin](https://html.spec.whatwg.org/multipage/origin.html#concept-origin) does \_not\_ include a trailing U+002F SOLIDUS
(\"`/`\"), but user agents SHOULD accept them silently:
`https://accounts.google.com/` is clearly intended to be the same as
`https://accounts.google.com`.

### 4.2. Algorithms

#### [4.2.1. ][ `FederatedCredential`'s `[[CollectFromCredentialStore]](origin, options, sameOriginWithAncestors)` ]
[`[[CollectFromCredentialStore]](origin, options, sameOriginWithAncestors)`] is called with an
[origin](https://html.spec.whatwg.org/multipage/origin.html#concept-origin) (`origin`), a
[`CredentialRequestOptions`](#dictdef-credentialrequestoptions) (`options`), and a boolean which is `true`
if and only if the calling context is [same-origin with its
ancestors](#same-origin-with-its-ancestors) (`sameOriginWithAncestors`). The algorithm
returns a set of [`Credential`](#credential) objects from the [credential
store](#concept-credential-store). If no matching
[`Credential`](#credential)
objects are available, the returned set will be empty.

1. Assert:
 `options`\[\"[`federated`](#dom-credentialrequestoptions-federated)\"\]
 [exists](https://infra.spec.whatwg.org/#map-exists).

2. If `sameOriginWithAncestors` is `false`, throw a
 \"[`NotAllowedError`](https://webidl.spec.whatwg.org/#notallowederror)\"
 [`DOMException`](https://webidl.spec.whatwg.org/#idl-DOMException).

 This restriction aims to address the concern raised
 in [§ 6.4 Origin Confusion](#security-origin-confusion).

3. Return the empty set if
 `options`\[\"[`federated`](#dom-credentialrequestoptions-federated)\"\] is not `true`.

4. Return the result of
 [retrieving](#abstract-opdef-credential-store-retrieve-a-list-of-credentials) credentials from the [credential
 store](#concept-credential-store) that match the following filter:

 1. The credential is a
 [`FederatedCredential`](#federatedcredential)

 2. The credential's
 [`[[origin]]`](#dom-credential-origin-slot) is the [same
 origin](https://html.spec.whatwg.org/multipage/browsers.html#same-origin) as `origin`.

 3. If
 `options`\[\"[`federated`](#dom-credentialrequestoptions-federated)\"\]\[\"[`providers`](#dom-federatedcredentialrequestoptions-providers)\"\]
 [exists](https://infra.spec.whatwg.org/#map-exists), its value
 [contains](https://infra.spec.whatwg.org/#list-contain) the credentials's
 [`provider`](#dom-federatedcredential-provider).

 4. If
 `options`\[\"[`federated`](#dom-credentialrequestoptions-federated)\"\]\[\"[`protocols`](#dom-federatedcredentialrequestoptions-protocols)\"\]
 [exists](https://infra.spec.whatwg.org/#map-exists), its value
 [contains](https://infra.spec.whatwg.org/#list-contain) the credentials's
 [`protocol`](#dom-federatedcredential-protocol).

#### [4.2.2. ][ `FederatedCredential`'s `[[Create]](origin, options, sameOriginWithAncestors)` ]
[`[[Create]](origin, options, sameOriginWithAncestors)`] is called with an
[origin](https://html.spec.whatwg.org/multipage/origin.html#concept-origin) (`origin`), a
[`CredentialCreationOptions`](#dictdef-credentialcreationoptions) (`options`), and a boolean which is `true`
if and only if the calling context is [same-origin with its
ancestors](#same-origin-with-its-ancestors) (`sameOriginWithAncestors`). The algorithm
returns a
[`FederatedCredential`](#federatedcredential) if one can be created, `null` otherwise, or throws an
[exception](https://webidl.spec.whatwg.org/#dfn-exception) in exceptional circumstances:

1. Assert:
 `options`\[\"[`federated`](#dom-credentialcreationoptions-federated)\"\]
 [exists](https://infra.spec.whatwg.org/#map-exists), and `sameOriginWithAncestors` is
 unused.

2. Set
 `options`\[\"[`federated`](#dom-credentialcreationoptions-federated)\"\]\'s
 [`origin`](#dom-federatedcredentialinit-origin) member's value to `origin`'s value.

3. Return the result of executing [Create a `FederatedCredential` from
 `FederatedCredentialInit`](#abstract-opdef-create-a-federatedcredential-from-federatedcredentialinit) given
 `options`\[\"[`federated`](#dom-credentialcreationoptions-federated)\"\]. If that threw an
 [exception](https://webidl.spec.whatwg.org/#dfn-exception), then rethrow that exception.

#### [4.2.3. ][ `FederatedCredential`'s `[[Store]](credential, sameOriginWithAncestors)` ]
[`[[Store]](credential, sameOriginWithAncestors)`] is called with a
[`FederatedCredential`](#federatedcredential) (`credential`), and a boolean which is
`true` if and only if the calling context is [same-origin with its
ancestors](#same-origin-with-its-ancestors) (`sameOriginWithAncestors`). The algorithm
returns `undefined` once `credential` is persisted to the
[credential
store](#concept-credential-store).

The algorithm will return a `NotAllowedError` if
`sameOriginWithAncestors` is not `true`.

1. Throw a
 \"[`NotAllowedError`](https://webidl.spec.whatwg.org/#notallowederror)\"
 [`DOMException`](https://webidl.spec.whatwg.org/#idl-DOMException) without altering the user agent's [credential
 store](#concept-credential-store) if `sameOriginWithAncestors` is `false`.

 This restriction aims to address the concern raised
 in [§ 6.4 Origin Confusion](#security-origin-confusion).

2. If the user agent's [credential
 store](#concept-credential-store) contains a
 [`FederatedCredential`](#federatedcredential) whose
 [`id`](#dom-credential-id) attribute is `credential`'s
 [`id`](#dom-credential-id) and whose
 [`[[origin]]`](#dom-credential-origin-slot) slot is the [same
 origin](https://html.spec.whatwg.org/multipage/browsers.html#same-origin) as `credential`'s
 [`[[origin]]`](#dom-credential-origin-slot), and whose
 [`provider`](#dom-federatedcredential-provider) is `credential`'s
 [`provider`](#dom-federatedcredential-provider), then return.

3. If the user grants permission to store credentials (as discussed
 when defining [user
 mediation](#user-mediated)), then store a
 [`FederatedCredential`](#federatedcredential) in the [credential
 store](#concept-credential-store) with the following properties:

 [`id`](#dom-credential-id)

 : `credential`'s
 [`id`](#dom-credential-id)

 [`name`](#dom-credentialuserdata-name),

 : `credential`'s
 [`name`](#dom-credentialuserdata-name)

 [`iconURL`](#dom-credentialuserdata-iconurl)

 : `credential`'s
 [`iconURL`](#dom-credentialuserdata-iconurl)

 [`[[origin]]`](#dom-credential-origin-slot)

 : `credential`'s
 [`[[origin]]`](#dom-credential-origin-slot)

 [`provider`](#dom-federatedcredential-provider)

 : `credential`'s
 [`provider`](#dom-federatedcredential-provider)

 [`protocol`](#dom-federatedcredential-protocol)

 : `credential`'s
 [`protocol`](#dom-federatedcredential-protocol)

#### 4.2.4. Create a `FederatedCredential` from `FederatedCredentialInit`

To [Create a `FederatedCredential` from
`FederatedCredentialInit`], given a
[`FederatedCredentialInit`](#dictdef-federatedcredentialinit) (`init`), run these steps.

1. Let `c` be a new
 [`FederatedCredential`](#federatedcredential) object.

2. If any of the following are the empty string, throw a
 [`TypeError`](https://webidl.spec.whatwg.org/#exceptiondef-typeerror)
 [exception](https://webidl.spec.whatwg.org/#dfn-exception):

 - `init`.[`id`](#dom-credentialdata-id)'s value

 - `init`.[`provider`](#dom-federatedcredentialinit-provider)'s value

3. Set `c`'s properties as follows:

 [`id`](#dom-credential-id)

 : `init`.[`id`](#dom-credentialdata-id)'s value

 [`provider`](#dom-federatedcredential-provider)

 : `init`.[`provider`](#dom-federatedcredentialinit-provider)'s value

 [`iconURL`](#dom-credentialuserdata-iconurl)

 : `init`.[`iconURL`](#dom-credentialuserdata-iconurl)'s value

 [`name`](#dom-credentialuserdata-name)

 : `init`.[`name`](#dom-credentialuserdata-name)'s value

 [`[[origin]]`](#dom-credential-origin-slot)

 : `init`.[`origin`](#dom-federatedcredentialinit-origin)'s value.

4. Return `c`.

## 5. User Mediation

Exposing credential information to the web via an API has a number of
potential impacts on user privacy. The user agent, therefore, MUST
involve the user in a number of cases in order to ensure that they
clearly understands what's going on, and with whom their credentials are
being shared.

We call a particular action [user mediated]
if it takes place after gaining a user's explicit consent. Consent might
be expressed through a user's direct interaction with a [credential
chooser](#credential-chooser) interface, for example. In general, [user
mediated](#user-mediated)
actions will involve presenting the user some sort of UI, and asking
them to make a decision.

An action is unmediated if it takes place silently, without explicit
user consent. For example, if a user configures their browser to grant
persistent credential access to a particular origin, credentials may be
provided without presenting the user with a UI requesting a decision.

Here we'll spell out a few requirements that hold for all [credential
types](#credential-type-registry-credential-type), but note that there's a good deal of latitude left up
to the user agent (which is in a priviliged position to assist the
user). Moreover, specific credential types may have distinct
requirements that exceed the requirements laid out more generally here.

### 5.1. Storing and Updating Credentials

Credential information is sensitive data, and users MUST remain in
control of that information's storage. Inadvertent credential storage
could, for instance, unexpectedly link a user's local profile on a
particular device to a specific online persona. To mitigate the risk of
surprise:

1. Credential information SHOULD NOT be stored or updated without [user
 mediation](#user-mediated). For example, the user agent could display a \"Save
 this credential?\" dialog box to the user in response to each call
 to
 [`store()`](#dom-credentialscontainer-store).

 User consent MAY be inferred if a user agent chooses to offer a
 persistant grant of consent in the form of an \"Always save
 passwords\" option (though we'd suggest that user agents should err
 on the side of something more narrowly scoped: perhaps \"Always save
 \_generated\_ passwords.\", or \"Always save passwords for this
 site.\").

2. User agents SHOULD notify users when credentials are stored. This
 might take the form of an icon in the address bar, or some similar
 location.

3. User agents MUST allow users to manually remove stored credentials.
 This functionality might be implemented as a settings page, or via
 interaction with a notification as described above.

### 5.2. Requiring User Mediation

By default, [user mediation](#user-mediated) is required for all
[origins](https://html.spec.whatwg.org/multipage/origin.html#concept-origin), as the relevant [prevent silent access
flag](#origin-prevent-silent-access-flag) in the [credential
store](#concept-credential-store) is set to `true`. Users MAY choose to grant an origin
persistent access to credentials (perhaps in the form of a \"Stay signed
into this site.\" option), which would set this flag to `false`. In this
case, the user would always be signed into that site, which is desirable
from the perspective of usability and convinience, but which might
nevertheless have surprising implications (consider a user agent which
syncs this flag's state across devices, for instance).

To mitigate the risk of surprise:

1. User agents MUST allow users to require [user
 mediation](#user-mediated)
 for a given origin or for all origins. This functionality might be
 implemented as a global toggle that overrides each origin's [prevent
 silent access
 flag](#origin-prevent-silent-access-flag) to return `false`, or via more granular settings
 for specific origins (or specific credentials on specific origins).

2. User agents MUST NOT set an
 [origin](https://html.spec.whatwg.org/multipage/origin.html#concept-origin)'s [prevent silent access
 flag](#origin-prevent-silent-access-flag) to `false` without [user
 mediation](#user-mediated). For example, the [credential
 chooser](#credential-chooser) described in [§ 5.3 Credential
 Selection](#user-mediated-selection) could have a checkbox which the
 user could toggle to mark a credential as available without
 mediation for the origin, or the user agent could have an onboarding
 process for its [credential
 manager](#credential-manager) which asked a user for a default setting.

3. User agents MUST notify users when credentials are provided to an
 origin. This could take the form of an icon in the address bar, or
 some similar location.

4. If a user clears her browsing data for an origin (cookies,
 localStorage, and so on), the user agent MUST set the [prevent
 silent access
 flag](#origin-prevent-silent-access-flag) to `true` for that origin.

### 5.3. Credential Selection

When responding to a call to
[`get()`](#dom-credentialscontainer-get) on an origin which requires [user
mediation](#user-mediated),
user agents MUST ask the user for permission to share credential
information. This SHOULD take the form of a [credential
chooser] which presents the user with a list of credentials
that are available for use on a site, allowing them to select one which
should be provided to the website, or to abort the request entirely.

The [chooser's](#credential-chooser) user interface SHOULD be implemented in such a way as
to be distinguishable from UI which a website could produce. For
example, the chooser might overlap the user agent's UI in some
unspoofable way.

The [chooser's](#credential-chooser) user interface MUST include an indication of the origin
which is requesting credentials.

The [chooser's](#credential-chooser) user interface SHOULD include all
[`Credential`](#credential)
objects associated with the origin that requested credentials.

User agents MAY internally associate information with each
[`Credential`](#credential)
object beyond the attributes specified in this document in order to
enhance the utility of such a chooser. For example, favicons could help
disambiguate identity providers, etc. Any additional information stored
MUST not be exposed directly to the web.

The [chooser's](#credential-chooser) behavior is not defined here: user agents are
encouraged to experiment with UI treatments that educate users about
their authentication options, and guide them through the process of
choosing a credential to present. That said, the interface to the
chooser is as follows:

The user agent can [ask the user to choose a
`Credential`], given a
[`CredentialRequestOptions`](#dictdef-credentialrequestoptions) (`options`), and a set of
[`Credential`](#credential)
objects from the [credential
store](#concept-credential-store) (`locally discovered credentials`).

This algorithm returns either `null` if the user chose not to share a
credential with the site, a
[`Credential`](#credential)
object if the user chose a specific credential, or a
[`Credential`](#credential)
[interface
object](https://webidl.spec.whatwg.org/#dfn-interface-object) if the user chose a type of credential.

It seems reasonable for the chooser interface to display the list of
`locally discovered credentials` to the user, perhaps
something like this exceptionally non-normative mock:

![A mockup of what a chooser might look
like.](./mock-chooser.png){height="400" width="450"}

If the `options` provided is not [matchable *a
priori*](#credentialrequestoptions-matchable-a-priori), then it might also make sense for the chooser
interface to list the [relevant credential interface
objects](#credentialrequestoptions-relevant-credential-interface-objects) for `options` that aren't covered by the
list of explicit credentials. If, for instance, a site accepts
webauthn-style authenticators, then \"Security Key\" might show up in
the chooser list with an appropriate icon.

Also, note that in some cases the user agent may skip the chooser
entirely. For example, if the only [relevant credential interface
objects](#credentialrequestoptions-relevant-credential-interface-objects) is one that itself requires user interaction, the user
agent may return that interface directly, and rely on its internal
mediation flow for user consent.

## 6. Security Considerations

The following sections represent guidelines for various security and
privacy considerations. Individual credential types may enforce stricter
or more relaxed versions of these guidelines.

### 6.1. Cross-domain credential access

Credentials are sensitive information, and user agents need to exercise
caution in determining when they can be safely shared with a website.
The safest option is to restrict credential sharing to the exact origin
on which they were saved. That is likely too restrictive for the web,
however: consider sites which divide functionality into subdomains like
`example.com` vs `admin.example.com`.

As a compromise between annoying users, and securing their credentials,
user agents:

1. MUST NOT share credentials between origins whose scheme components
 represent a downgrade in security. That is, it may make sense to
 allow credentials saved on `http://example.com/` to be made
 available to `https://example.com/` (in order to encourage
 developers to migrate to secure transport), but the inverse would be
 dangerous.

2. MAY use the Public Suffix List
 [\[PSL\]](#biblio-psl "Public Suffix List") to
 determine the effective scope of a credential by comparing the
 [registerable
 domain](https://publicsuffix.org/list/#) of the credential's
 [`[[origin]]`](#dom-credential-origin-slot) with the origin in which
 [`get()`](#dom-credentialscontainer-get) is called. That is: credentials saved on
 `https://admin.example.com/` and `https://example.com/` MAY be
 offered to users when
 [`get()`](#dom-credentialscontainer-get) is called from `https://www.example.com/`, and vice
 versa.

3. MUST NOT offer credentials to an origin in response to
 [`get()`](#dom-credentialscontainer-get) without [user
 mediation](#user-mediated)
 if the credential's origin is not an exact match for the calling
 origin. That is,
 [`Credential`](#credential) objects for `https://example.com` would not be
 returned directly to `https://www.example.com`, but could be offered
 to the user via the chooser.

### 6.2. Credential Leakage

Developers are well-advised to take some precautions to mitigate the
risk that a cross-site scripting attack could turn into persistent
access to a user's account by setting a reasonable Content Security
Policy
[\[CSP\]](#biblio-csp "Content Security Policy Level 3")
which restricts the endpoints to which data can be sent. In particular,
developers should ensure that the following directives are set,
explicitly or implicitly, in their pages\' policies:

- [script-src](https://w3c.github.io/webappsec-csp/#script-src) and
 [object-src](https://w3c.github.io/webappsec-csp/#object-src) both restrict script execution on a page, making it
 less likely that a cross-site scripting attack will succeed in the
 first place. If sites are populating
 [`form`](https://html.spec.whatwg.org/multipage/forms.html#the-form-element) elements, also
 [form-action](https://w3c.github.io/webappsec-csp/#form-action) directives should be set.

- [connect-src](https://w3c.github.io/webappsec-csp/#connect-src) restricts the origins to which
 [`fetch()`](https://fetch.spec.whatwg.org/#dom-global-fetch) may submit data (which mitigates the risk
 that credentials could be exfiltrated to `evil.com`).

- [child-src](https://w3c.github.io/webappsec-csp/#child-src) restricts the nested browsing contexts which may be
 embedded in a page, making it more difficult to inject a malicious
 `postMessage()` target.
 [\[HTML\]](#biblio-html "HTML Standard")

Developers should, of course, also properly escape input and output, and
consider using other layers of defense, such as Subresource Integrity
[\[SRI\]](#biblio-sri "Subresource Integrity") to
further reduce risk.

When defining specific credential types, specific credential types
SHOULD give due consideration to the ways in which credential data can
be transmitted over the wire. It might be reasonable, for example, to
define transmission mechanisms which are restricted to same-origin
endpoints.

### 6.3. Insecure Sites

User agents MUST NOT expose the APIs defined here to environments which
are not [secure
contexts](https://html.spec.whatwg.org/multipage/webappapis.html#secure-context). User agents might implement autofill mechanisms which
store user credentials and fill sign-in forms on [non-potentially
trustworthy
URLs](https://w3c.github.io/webappsec-secure-contexts/#potentially-trustworthy-url), but those sites cannot be trusted to interact directly
with the [credential
manager](#credential-manager) in any meaningful way, and those sites MUST NOT have
access to credentials saved in [secure
contexts](https://html.spec.whatwg.org/multipage/webappapis.html#secure-context).

### 6.4. Origin Confusion

If framed pages have access to the APIs defined here, it might be
possible to confuse a user into granting access to credentials for an
origin other than the [top-level browsing
context](https://html.spec.whatwg.org/multipage/document-sequences.html#top-level-browsing-context), which is the only security origin which users can
reasonably be expected to understand.

This document exposes the Credential Management APIs to those contexts,
as it's likely that some credential types will be straightforward to
make available if user agents put enough thought and context into their
UI.

Specific credential types, however, will be difficult to expose in those
contexts without risk. Those credential types are restricted via checks
in their
[`[[Create]](origin, options, sameOriginWithAncestors)`](#dom-credential-create-slot),
[`[[CollectFromCredentialStore]](origin, options, sameOriginWithAncestors)`](#dom-credential-collectfromcredentialstore-slot),
[`[[DiscoverFromExternalSource]](origin, options, sameOriginWithAncestors)`](#dom-credential-discoverfromexternalsource-slot), and
[`[[Store]](credential, sameOriginWithAncestors)`](#dom-credential-store-slot) methods, as appropriate.

For example
[`PasswordCredential`](#passwordcredential)'s
[`[[CollectFromCredentialStore]](origin, options, sameOriginWithAncestors)`](#dom-passwordcredential-collectfromcredentialstore-slot) method will immedietely return an empty set if called
from inside a
[`Worker`](https://html.spec.whatwg.org/multipage/workers.html#worker), or a non-[top-level browsing
context](https://html.spec.whatwg.org/multipage/document-sequences.html#top-level-browsing-context).

### 6.5. Signing-Out

If a user has chosen to automatically sign-in to websites, as discussed
in [§ 5.2 Requiring User Mediation](#user-mediation-requirement), then
the user agent will provide credentials to an origin whenever it asks
for them. The website can instruct the user agent to suppress this
behavior by calling
[`CredentialsContainer`](#credentialscontainer)'s
[`preventSilentAccess()`](#dom-credentialscontainer-preventsilentaccess) method, which will turn off automatic sign-in for a
given origin.

The user agent relies on the website to do the right thing; an
inattentive (or malicious) website could simply neglect to call this
method, causing the user agent to continue providing credentials against
the user's apparent intention. This is marginally worse than the
status-quo of a site that doesn't clear user credentials when they click
\"Sign-out\", as the user agent becomes complicit in the authentication.

The user MUST have some control over this behavior. As noted in [§ 5.2
Requiring User Mediation](#user-mediation-requirement), clearing cookies
for an origin will also reset that origin's [prevent silent access
flag](#origin-prevent-silent-access-flag) the [credential
store](#concept-credential-store) to `true`. Additionally, the user agent SHOULD provide
some UI affordance for disabling automatic sign-in for a particular
origin. This could be tied to the notification that credentials have
been provided to an origin, for example.

## 7. Privacy Considerations

### 7.1. Timing Attacks

If the user has no credentials for an origin, a call to
[`get()`](#dom-credentialscontainer-get) will resolve very quickly indeed. A malicious website
could distinguish between a user with no credentials and a user with
credentials who chooses not to share them.

User agents SHOULD also rate-limit credential requests. It's almost
certainly abusive for a page to request credentials more than a few
times in a short period.

### 7.2. Chooser Leakage

If a user agent's [credential
chooser](#credential-chooser) displays images supplied by an origin (for example, if
a [`Credential`](#credential) displays a site's favicon), then, requests for these
images MUST NOT be directly tied to instantiating the chooser in order
to avoid leaking chooser usage. One option would be to fetch the images
in the background when saving or updating a
[`Credential`](#credential), and to cache them for the lifetime of the
[`Credential`](#credential).

These images MUST be fetched with the [credentials
mode](https://fetch.spec.whatwg.org/#concept-request-credentials-mode) set to \"`omit`\", the [service-workers
mode](https://fetch.spec.whatwg.org/#request-service-workers-mode) set to \"`none`\", the
[client](https://fetch.spec.whatwg.org/#concept-request-client) set to `null`, the
[initiator](https://fetch.spec.whatwg.org/#concept-request-initiator) set to the empty string, and the
[destination](https://fetch.spec.whatwg.org/#concept-request-destination) \"`subresource`\".

Moreover, if the user agent allows the user to change either the name or
icon associated with the credential, the alterations to the data SHOULD
NOT be exposed to the website (consider a user who names two credentials
for an origin \"My fake account\" and \"My real account\", for
instance).

### 7.3. Locally Stored Data

This API offers an
[origin](https://html.spec.whatwg.org/multipage/origin.html#concept-origin) the ability to store data persistently along with a
user's profile. Since most user agents treat credential data differently
than \"browsing data\" (cookies, etc.) this might have the side effect
of surprising a user who might believe that all traces of an origin have
been wiped out when they clear their cookies.

User agents SHOULD provide UI that makes it clear to a user that
credential data is stored for an origin, and SHOULD make it easy for
users to remove such data when they're no longer interested in keeping
it around.

## 8. Implementation Considerations

*This section is non-normative.*

### 8.1. Website Authors

Add some thoughts here about when and
how the API should be used, especially with regard to
[`mediation`](#dom-credentialrequestoptions-mediation). [\[w3c/webappsec Issue
#290\]](https://github.com/w3c/webappsec/issues/290)

Describe encoding restrictions of
submitting credentials by
[`fetch()`](https://fetch.spec.whatwg.org/#dom-global-fetch) with a
[`FormData`](https://xhr.spec.whatwg.org/#interface-formdata) body.

When performing feature detection for a given credential type,
developers are encouraged to verify that the relevant
[`Credential`](#credential)
specialization is present, rather than relying on the presence of
`navigator.credentals`. The latter verifies the existence of the API
itself, but does not ensure that the specific kind of credential
necessary for a given site is supported. For example, if a given site
requires passwords, checking `if (window.PasswordCredential)` is the
most effective verification of support.

### 8.2. Extension Points

This document provides a generic, high-level API that's meant to be
extended with specific types of
[credentials](#concept-credential) that serve specific authentication needs. Doing so is,
hopefully, straightforward:

1. Define a new interface that inherits from
 [`Credential`](#credential):

 :::
 (#example-99055e03)
 [Exposed=Window,
 SecureContext]
 interface ExampleCredential : Credential {
 // Definition goes here.
 };
 :::

2. Define appropriate
 [`[[Create]](origin, options, sameOriginWithAncestors)`](#dom-credential-create-slot),
 [`[[CollectFromCredentialStore]](origin, options, sameOriginWithAncestors)`](#dom-credential-collectfromcredentialstore-slot),
 [`[[DiscoverFromExternalSource]](origin, options, sameOriginWithAncestors)`](#dom-credential-discoverfromexternalsource-slot), and
 [`[[Store]](credential, sameOriginWithAncestors)`](#dom-credential-store-slot) methods on `ExampleCredential`'s [interface
 object](https://webidl.spec.whatwg.org/#dfn-interface-object).
 [`[[CollectFromCredentialStore]](origin, options, sameOriginWithAncestors)`](#dom-credential-collectfromcredentialstore-slot) is appropriate for
 [credentials](#concept-credential) that remain
 [effective](#credential-effective) forever and can therefore simply be copied out of
 the [credential
 store](#concept-credential-store), while
 [`[[DiscoverFromExternalSource]](origin, options, sameOriginWithAncestors)`](#dom-credential-discoverfromexternalsource-slot) is appropriate for
 [credentials](#concept-credential) that need to be re-generated from a [credential
 source](#credential-source).

 Long-running operations, like those in
 [`PublicKeyCredential`](https://w3c.github.io/webauthn/#publickeycredential)'s
 [`[[Create]](origin, options, sameOriginWithAncestors)`](https://w3c.github.io/webauthn/#dom-publickeycredential-create-slot) and
 [`[[DiscoverFromExternalSource]](origin, options, sameOriginWithAncestors)`](https://w3c.github.io/webauthn/#dom-publickeycredential-discoverfromexternalsource-slot) operations are encouraged to use `options.signal`
 to allow developers to abort the operation. See [DOM § 3.3 Using
 AbortController and AbortSignal objects in
 APIs](https://dom.spec.whatwg.org/#abortcontroller-api-integration)
 for detailed instructions.

 :::
 (#example-0ae174c3) `ExampleCredential`'s
 `[[CollectFromCredentialStore]](origin, options, sameOriginWithAncestors)`
 internal method is called with an
 [origin](https://html.spec.whatwg.org/multipage/webappapis.html#concept-settings-object-origin) (`origin`), a CredentialRequestOptions object
 (`options`), and a boolean which is `true` if and only if the
 calling context is [same-origin with its
 ancestors](#same-origin-with-its-ancestors). The algorithm returns a set of
 [`Credential`](#credential) objects that match the options provided. If no
 matching [`Credential`](#credential) objects are available, the returned set will be
 empty.
 1. Assert: `options`\[`example`\] exists.

 2. If `options`\[`example`\] is not truthy, return the empty set.

 3. For each *credential* in the [credential
 store](#concept-credential-store):

 1. \...
 :::

3. Define the value of the `ExampleCredential` [interface
 object](https://webidl.spec.whatwg.org/#dfn-interface-object)'s
 [`[[type]]`](#dom-credential-type-slot) slot:

 :::
 (#example-b9aa85d8) The `ExampleCredential` [interface
 object](https://webidl.spec.whatwg.org/#dfn-interface-object) has an internal slot named `[[type]]` whose value
 is the string \"`example`\".
 :::

4. Define the value of the `ExampleCredential` [interface
 object](https://webidl.spec.whatwg.org/#dfn-interface-object)'s
 [`[[discovery]]`](#dom-credential-discovery-slot) slot:

 :::
 (#example-4fc96e36) The `ExampleCredential` [interface
 object](https://webidl.spec.whatwg.org/#dfn-interface-object) has an internal slot named `[[discovery]]` whose
 value is
 \"[`credential store`](#dom-credential-discovery-credential-store)\".
 :::

5. Extend
 [`CredentialRequestOptions`](#dictdef-credentialrequestoptions) with the options the new credential type needs to
 respond reasonably to
 [`get()`](#dom-credentialscontainer-get):

 :::
 (#example-b76ecbfb)
 dictionary ExampleCredentialRequestOptions {
 // Definition goes here.
 };

 partial dictionary CredentialRequestOptions {
 ExampleCredentialRequestOptions example;
 };
 :::

6. Extend
 [`CredentialCreationOptions`](#dictdef-credentialcreationoptions) with the data the new credential type needs to
 create `Credential` objects in response to
 [`create()`](#dom-credentialscontainer-create):

 :::
 (#example-a3c18cc7)
 dictionary ExampleCredentialInit {
 // Definition goes here.
 };

 partial dictionary CredentialCreationOptions {
 ExampleCredentialInit example;
 };
 :::

7. If the new credential type supports
 [`conditional`](#dom-credentialmediationrequirement-conditional) [user
 mediation](#user-mediated), define
 `ExampleCredential/isConditionalMediationAvailable()` to return [a
 promise resolved
 with](https://webidl.spec.whatwg.org/#a-promise-resolved-with) `true`.

8. If the new credential type always enforces a fixed
 [`CredentialMediationRequirement`](#enumdef-credentialmediationrequirement), define the value of the `ExampleCredential`
 [interface
 object](https://webidl.spec.whatwg.org/#dfn-interface-object)'s
 [`[[implicitMediation]]`](#dom-credential-implicitmediation-slot) slot accordingly.

9. Following the procedure in [§ 2.1.2.1 Registration Entry
 Requirements and Update Process](#sctn-registry-requirements), add
 an entry to the [Credential Type Registry](#sctn-cred-type-registry)
 for the new \"example\" [credential
 type](#credential-type-registry-credential-type) and its corresponding:

 - [`CredentialCreationOptions`](#dictdef-credentialcreationoptions)\' and
 [`CredentialRequestOptions`](#dictdef-credentialrequestoptions)\' [Options Member
 Identifier](#credential-type-registry-options-member-identifier) (in this case it is \"example\"), and

 - [Appropriate Interface
 Object](#credential-type-registry-appropriate-interface-object)
 [identifier](https://webidl.spec.whatwg.org/#dfn-identifier) (in this case it is `ExampleCredential`).

 The [credential
 type](#credential-type-registry-credential-type)'s options dictionaries\' [Options Member
 Identifier](#credential-type-registry-options-member-identifier) must be the same in both
 [`CredentialCreationOptions`](#dictdef-credentialcreationoptions) and
 [`CredentialRequestOptions`](#dictdef-credentialrequestoptions), and should be the same as the [credential
 type](#credential-credential-type) value in the
 [`Credential`](#credential) [interface
 object](https://webidl.spec.whatwg.org/#dfn-interface-object)'s
 [`[[type]]`](#dom-credential-type-slot) slot.

You might also find that new primitives are necessary. For instance, you
might want to return many
[`Credential`](#credential)
objects rather than just one in some sort of complicated, multi-factor
sign-in process. That might be accomplished in a generic fashion by
adding a `getAll()` method to
[`CredentialsContainer`](#credentialscontainer) which returned a `sequence<Credential>`, and defining a
reasonable mechanism for dealing with requesting credentials of distinct
types.

For any such extension, we recommend getting in touch with
[public-webappsec@](mailto:public-webappsec@w3.org) for consultation and
review.

### 8.3. Browser Extensions

Ideally, user agents that implement an extension system of some sort
will allow third-parties to hook into these API endpoints in order to
improve the behavior of third party credential management software in
the same way that user agents can improve their own via this imperative
approach.

This could range from a complex new API that the user agent mediates, or
simply by allowing extensions to overwrite the
[`get()`](#dom-credentialscontainer-get) and
[`store()`](#dom-credentialscontainer-store) endpoints for their own purposes.

## 9. Future Work

*This section is non-normative.*

The API defined here does the bare minimum to expose user agent's
[credential managers](#credential-manager) to the web, and allows the web to help those
[credential managers](#credential-manager) understand when federated identity providers are in
use. The next logical step will be along the lines sketched in documents
like [\[WEB-LOGIN\]](#biblio-web-login "web-login")
(and, to some extent, Mozilla's BrowserID
[\[BROWSERID\]](#biblio-browserid "BrowserID")).

The user agent is in the unique position of being able to effectively
mediate the relationship between users, identity providers, and
websites. If the user agent can remove some of the risk and confusion
associated with the typical authentication flows, users will be in a
significantly better position than today.

A natural way to expose this information might be to extend the
[`FederatedCredential`](#federatedcredential) interface with properties like authentication tokens,
and possibly to add some form of manifest format with properties that
declare the authentication type which the provider supports.

The API described here is designed to be extensible enough to support
use cases that require user interaction, perhaps with websites other
than the one which requested credentials. We hope that the Promise-based
system we've settled on is extensible enough to support these kinds of
asynchronous flows which could require some level of interaction between
multiple browsing contexts (e.g. mediated activity on `idp.com` might
resolve a Promise handed back to `rp.com`) or between devices and user
agents (e.g.
[\[WEBAUTHN\]](#biblio-webauthn "Web Authentication:An API for accessing Public Key Credentials Level 1"))
in the future without redesigning the API from the ground up.

Baby steps.
