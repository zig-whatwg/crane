# Spec Compliance: A DevTools override reaches only the contexts of its own session

**Date**: 2026-12-02
**Lesson**: A CDP override sent to a page session changes what that page reports. Whether a worker sees it depends on the field and on whether the client also sent it to the worker's own session, so probe each context separately.

**Why**: Blink applies DevTools overrides through per-context probes (probe::ApplyAcceptLanguageOverride, ApplyUserAgentOverride). Those probes reach only the inspector agents of the DevTools session attached to that context. A dedicated worker has its own target and session. Some fields still reach a worker without one, because the worker copies them from its owner as it is made: the user agent goes into DedicatedWorker::CreateGlobalScopeCreationParams. Other fields are read from the worker's creation params alone, and the languages are one of them: WorkerNavigator::GetAcceptLanguages. A source comment that says the override is applied "to allow for workers to respect the override" (NavigatorLanguage::EnsureUpdatedLanguage) means a worker whose OWN session carries the override.

**What Happened**: Lane cdph read that comment as "workers follow the page's acceptLanguage override", and Crane's dedicated worker copied the tab's Accept-Language for its navigator.languages. Lane netnav2's probe found Chrome's worker reports the default. Lane smalls5 probed again on 2026-12-02 (Chrome 157 headless, a page session alone, acceptLanguage fr-FR,de):
- the page reported [fr-FR, de];
- a dedicated worker and a nested worker both reported [en-US, en];
- both workers carried the override's userAgent.

The equivalent automation command in Firefox, WebDriver BiDi emulation.setLocaleOverride, does reach the workers ([fr-FR] in both). That is HTML's "WebDriver BiDi emulated language", which reaches a worker through its related navigables. So the two protocols differ by design.

**Fix**: impls/NavigatorLanguage.zig reads only a Window's tab override, and the worker's user agent copy no longer carries an Accept-Language (ruling smalls5-1). The tests name GH #87: an override sent to a worker target's own session is the path to a worker once CDP worker targets exist.

**Takeaway**: **Probe a DevTools override in the page, a dedicated worker and a nested worker, field by field, with the page session alone. Treat a CDP command and its BiDi counterpart as separate mechanisms with separate references.**
