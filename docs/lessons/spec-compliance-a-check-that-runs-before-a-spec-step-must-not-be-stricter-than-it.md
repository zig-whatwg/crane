# Spec Compliance: A check that runs before a spec step must not be stricter than it

**Date**: 2026-12-11
**Lesson**: Crane's framebusting deviation refused a top navigation before HTML's own javascript: URL check could run. The deviation compared origins, while the spec step compares origins with their domains, so the spec's answer was never reached.

**Why**: A stated deviation that refuses early replaces every spec step after it. HTML's "navigate to a javascript: URL" step 4 lets an initiator that is same origin-domain with the target's document run the URL, and document.domain set on both sides is exactly how a subdomain gets there. Crane's framebusting check (user_activation.topNavigationBlocked), a golden-rule-2 deviation that Firefox and Safari ship, ran first and exempted only a source same ORIGIN with top. So a same-domain subdomain got a SecurityError that no spec step produces.

**What Happened**: crane/xo-javascript-domain.sub.html "A javascript: URL from a subdomain with the same domain runs" got "SecurityError" where it expected "queued" (#252). The engines the deviation cites disagreed on exactly this point:
- WebKit's canAccessAncestor asks SecurityOrigin::isSameOriginDomain, so it counts document.domain.
- Gecko's SameOriginWithTop compares principals with Equals, which ignores document.domain.
- Chrome has no such check.

The deviation's comment had said "allowed by all three" for "same origin", which was true for same origin and silent on same origin-domain. A probe split 2-1: Chrome and Safari run the URL, Firefox does not.

**Fix**: The exemption compares the two active windows with dom.global_settings.sameOriginDomain (ruling conf1-1), and its comment names each engine's comparison.

**Takeaway**: **When a deviation refuses before a spec step, list the inputs that step accepts and check that the deviation lets each of them through. Its comparison must be the step's comparison (origin-domain, not origin), or the deviation replaces the spec's answer for cases no browser asked it to change.**
