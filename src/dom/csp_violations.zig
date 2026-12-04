//! CSP §5.5 "Report a violation", the global's side: a violation of a
//! global's policy (csp.violation_events.Violation) becomes a
//! securitypolicyviolation event, fired in a queued task at the element
//! that caused it - while that element is connected to the Window's
//! document - else at the Window's document, or at the WorkerGlobalScope.
//!
//! Finders reach a global through a `Reporter` (`reporterFor`): a request
//! takes its client's ("populate request from client"), the inline script
//! check its document's window's. Everything is reached through interfaces
//! and dom.fire_event; no impl is named.
//!
//! The violation's global-side fields (§2.4.1): its url is the global's
//! (the realm's document URL - a worker's creation URL), its referrer a
//! Window's document's referrer. Not modelled, stated: its status - the
//! HTTP status of the resource the global was made from is not kept, so a
//! global whose URL is HTTP(S) reports 200 and any other 0. Its source file,
//! line and column (§2.4.1
//! step 2) are the running script's, when the engine can say
//! (engine.runningScriptLocation: V8 can; JavaScriptCore and QuickJS
//! cannot, and report none) - else the location a finder carried for the
//! script that started what it checked (Violation.location: an img's
//! request), else, for an element's inline content, where it starts.
//!
//! Spec: https://w3c.github.io/webappsec-csp/#report-violation

const std = @import("std");
const runtime = @import("runtime");
const engine = @import("engine");
const interfaces = @import("interfaces");
const dictionaries = @import("dictionaries");
const enums = @import("enums");
const webidl = @import("webidl");
const csp = @import("csp");
const fire_event = @import("fire_event.zig");
const policy_containers = @import("policy_containers.zig");
const rare_data = @import("node_rare_data.zig");
const trusted_types = @import("trusted_types.zig");
const reporting = @import("reporting.zig");
const fetch = @import("fetch");

const log = std.log.scoped(.csp_violations);

pub const Reporter = csp.violation_events.Reporter;
pub const Violation = csp.violation_events.Violation;

/// CSP §6.3.1.1, called by HTML "set the frozen base URL" after parsing
/// `base` against the document's fallback base URL. The base-freezing owner
/// handles a blocked result. Reading baseURI must not call it:
/// reports belong to insertion/href changes, and a later policy must not
/// retroactively change an already frozen URL.
/// A document without a Window still checks its policies, but cannot report.
pub fn isBaseAllowedForDocument(document: *runtime.Instance, base: []const u8) bool {
    // Step 1: the associated Document's policy container (CSP §4.2.2).
    const list = documentCspList(document);
    if (list.isEmpty()) return true;
    const window = interfaces.Document.get_defaultView(document) catch null;
    return csp.directives.base_uri.isBaseAllowed(list, base, if (window) |global| reporterFor(global) else null);
}

/// CSP §4.2.3 "Should element's inline type behavior be blocked by Content
/// Security Policy?" for `element`'s inline `inline_type` behaviour with
/// `source`: true for "Blocked". `matching` is what §6.7.3 reads of the
/// element - its nonce when it is nonceable, whether it is a parser-inserted
/// script.
///
/// For each policy of the element's node document's global object's CSP list
/// (`inlineCheckScope`), the inline check of the directive §6.8.4 picks
/// (csp.inline_check); a policy it
/// blocks reports a violation - the effective directive for inline checks,
/// resource "inline", the element, a sample under 'report-sample' - and
/// blocks when it is enforced. A monitored policy reports and lets it
/// through.
///
/// The violation's global (step 3.1.3, "the current settings object's
/// global object") is the element's node document's window. That is what
/// Blink, Gecko and WebKit report to, and what WPT reads: an attribute set
/// from the parent on an element of a child frame's document reports to the
/// child frame (securitypolicyviolation/targeting-for-inline-handler-on-
/// subframe-element.html) - while the parent's script is the current one.
/// A document with no window reports to no one, except a style attribute's
/// check, which its relevant global's policies decide (`inlineCheckScope`).
///
/// Spec: https://w3c.github.io/webappsec-csp/#should-block-inline
pub fn shouldBlockInline(
    element: *runtime.Instance,
    inline_type: csp.inline_check.InlineType,
    source: []const u8,
    matching: csp.inline_check.Element,
) bool {
    // 1. "Assert: element is not null."
    // "element's Document's global object's CSP list" (`inlineCheckScope`).
    // One that cannot be found fails closed (`documentCspList`): an element
    // always has a node document, and not knowing its policies is not having
    // none.
    const document = (interfaces.Node.get_ownerDocument(element) catch null) orelse return true;
    const scope = inlineCheckScope(document, inline_type);
    const list = scope.list;
    if (list.isEmpty()) return false;
    var eligible = matching;
    // §6.7.3.1 "Is element nonceable?", reached by §6.7.3.3 step 2: a
    // supplied nonce (step 1: the element has one) cannot authorize an
    // element that is not nonceable.
    if (eligible.nonce != null and !isNonceable(element, inline_type == .script)) eligible.nonce = null;
    const window = scope.global;
    // A list that could not record a policy blocks everything (fail closed,
    // csp.CSPList.unenforceable).
    if (list.blocksEverything()) return true;
    // 2. Let result be "Allowed".
    var blocked = false;
    // 3. For each policy of the CSP list:
    for (list.policies.items) |*policy| {
        // 3.1.1. A directive whose inline check allows it is skipped.
        const directive = csp.inline_check.blockingDirective(policy, eligible, inline_type, source) orelse continue;
        // 3.1.2-3.1.7. A violation of the effective directive for inline
        // checks, its resource "inline", its element the element, a sample
        // when the directive asks for one - reported.
        if (window) |w| reportViolationAt(w, &.{
            .policy = policy,
            .effective_directive = csp.inline_check.effectiveDirectiveForInlineCheck(inline_type),
            .resource = .@"inline",
            .element = element,
            .sample = csp.violation_events.sampleFor(directive, source),
        }, matching.position);
        // 3.1.8. "If policy's disposition is "enforce", then set result to
        // "Blocked"."
        if (policy.disposition == .enforce) blocked = true;
    }
    // 4. Return result.
    return blocked;
}

/// What §4.2.3 reads of an element's node document `document`: "element's
/// Document's global object" - to which its violations go - and that
/// global's CSP list.
const InlineCheckScope = struct {
    list: *const csp.CSPList,
    /// Null: a document whose global cannot be found, which reports to no
    /// one and still blocks.
    global: ?*runtime.Instance,
};

/// A document with a browsing context reads its Window, whose CSP list is
/// the document's own policy container's (§4.2.2).
///
/// A document without one - DOMParser's, createHTMLDocument's, a template's
/// contents owner, a document whose frame was discarded - has no Window, and
/// HTML gives it an empty policy container. The browsers then part by the
/// inline type, and Crane follows each (golden rule 2, no newer spec):
///
/// - A STYLE ATTRIBUTE is checked against the element's document's relevant
///   global object - the global of the realm the document was made in, for
///   DOMParser, createHTMLDocument and template contents the creating Window
///   - whose policies decide and receive the violation. So a style attribute
///   parsed into an inert document stays unapplied when the element is
///   adopted into the page that made it (HTML 3.2.6.5). Chrome 157 and
///   Firefox 160 pass content-security-policy/style-src/style-src-attr-
///   blocked-{domparser-adopt,createhtmldocument-adopt,template-move}.html
///   2/2 (wpt.fyi runs 4786307730243584, 4877168468033536); Safari 27.2 times
///   out 0/2 (6479119966273536), and WebKit has since done the same
///   (322461@main: StyledElement::styleAttributeChanged checks the policy of
///   contextDocument(), the document that created the inert one).
/// - Everything else - an event handler content attribute above all - reads
///   the document's own empty list: nothing is blocked or reported. Firefox
///   160 and Safari 27.2 pass content-security-policy/securitypolicyviolation/
///   no-violation-for-inline-handler-in-document-without-browsing-context.html
///   5/5 (Chrome 157 reports on the creator, 0/5, and has since stopped:
///   Chromium 1728709, "Skip CSP check on inline handler set in document
///   without window", wpt dcbd71020c). A script or a style element there
///   never runs or applies: one adopted into a page is checked again there.
fn inlineCheckScope(document: *runtime.Instance, inline_type: csp.inline_check.InlineType) InlineCheckScope {
    if (interfaces.Document.get_defaultView(document) catch null) |window| {
        return .{ .list = documentCspList(document), .global = window };
    }
    if (inline_type == .style_attribute) {
        if (trusted_types.relevantGlobalOf(document)) |global| {
            if (trusted_types.cspListOf(global)) |list| return .{ .list = list, .global = global };
        }
    }
    return .{ .list = documentCspList(document), .global = null };
}

/// CSP §6.7.3.1 "Is element nonceable?" steps 2-4 for `element`, which has
/// a nonce attribute (step 1 is the caller's: it supplies a nonce only for
/// an element with one). `is_script` is step 2's "element is a script
/// element" (an HTML or SVG script).
///
/// Step 2: a script with dangling markup in an attribute's name or value is
/// not nonceable. The native attribute list is read, without creating Attr
/// wrappers. Blink's ContentSecurityPolicy::IsNonceableElement uses the same
/// scan; Chrome and Firefox pass non-nonceable-elements.html (10/10,
/// cc74d2669f).
///
/// Step 3: an element whose token had a duplicate-attribute parse error is
/// not nonceable - the parser's record (`markParsedDuplicateAttribute`; HTML
/// has yet to name the hook, whatwg/html#3257).
pub fn isNonceable(element: *runtime.Instance, is_script: bool) bool {
    // 2.
    if (is_script) {
        const attributes = @import("element_attributes.zig");
        for (0..attributes.count(element)) |index| {
            const attribute = attributes.at(element, index) orelse continue;
            if (containsDanglingMarkup(attribute.local_name) or
                containsDanglingMarkup(attribute.value) or
                (if (attribute.prefix) |prefix| containsDanglingMarkup(prefix) else false))
            {
                return false;
            }
        }
    }
    // 3.
    if (rare_data.flag(rare_data.of(element), .parsed_duplicate_attribute)) return false;
    // 4. "Return "Nonceable"."
    return true;
}

/// The cryptographic nonce a script element's fetch carries (HTML "prepare
/// the script element": the script fetch options' cryptographic nonce, its
/// [[CryptographicNonce]]): `nonce`, or "" when the element is not
/// nonceable (`isNonceable`), so no nonce-source can match its request.
///
/// Golden rule 2 (no newer spec): HTML hands the slot to the fetch as it
/// is, and CSP asks 6.7.3.1 only for inline checks; Chrome 157, Firefox 160
/// and Safari 27.2 all apply it to an external script's nonce too -
/// content-security-policy/script-src/nonce-enforce-blocked.html expects
/// its seven external scripts with dangling markup or a duplicate attribute
/// blocked and reported, 1/1 in all three (wpt.fyi 4786307730243584,
/// 4877168468033536, 6479119966273536). Blink's ScriptLoader takes the
/// fetch's nonce from ScriptElementBase::GetNonceForElement, which is empty
/// for an element IsNonceableElement rejects.
pub fn nonceableScriptNonce(element: *runtime.Instance, nonce: []const u8) []const u8 {
    if (nonce.len == 0) return nonce;
    return if (isNonceable(element, true)) nonce else "";
}

/// HTML's parser, once it has appended the attributes of an element made
/// for a token with a duplicate-attribute parse error: remember it for
/// §6.7.3.1 step 3. A flag never makes a block, and an element with no
/// block has no nonce - its nonce attribute's change steps make the block's
/// `nonce` field - so step 1 already answers "Not Nonceable" for it.
/// Stated deviation: a nonce script gives such an element later is not
/// refused by step 3. Script that can set a nonce attribute can run script
/// already: step 3 guards against dangling markup that merges into a
/// parsed tag, which this records.
pub fn markParsedDuplicateAttribute(element: *runtime.Instance) void {
    const a = rare_data.access(element) orelse return;
    if (a.holder.block == null) return;
    rare_data.setFlag(a.holder, .parsed_duplicate_attribute, true);
}

fn containsDanglingMarkup(value: []const u8) bool {
    for ([_][]const u8{ "<script", "<style", "<link" }) |signal| {
        if (std.ascii.findIgnoreCase(value, signal) != null) return true;
    }
    return false;
}

/// CSP 4.2.4 "Should navigation request of type be blocked by Content
/// Security Policy?" for HTML "navigate to a javascript: URL" step 5's
/// request: its URL `url` (serialized), its policy container's CSP list
/// `csp_list` - the initiator's - and its client's global `client`, whose
/// default policy runs and to which violations go (null: neither).
/// `isValidUrl` is the URL parser's verdict on a string.
///
/// Step 3 runs both pre-navigation checks a directive has:
/// require-trusted-types-for's (Trusted Types 4.2.1.1,
/// dom.trusted_types.javascriptUrlPreNavigationCheck), which may set the
/// request's URL to the default policy's value, and form-action's, for a
/// `navigation_type` of form submission. Step 4, for a result still
/// "Allowed", is the javascript: URL's inline check of type "navigation" -
/// on the URL as step 3 left it. Within step 3, the Trusted Types check
/// runs for every policy before form-action's does: the two never apply to
/// the same navigation except a form submitted to a javascript: URL.
///
/// Returns what the navigation goes on with: the URL as it was, a
/// rewritten one (OWNED by `allocator`), or nothing.
///
/// `container` is the navigated navigable's container - an iframe navigated
/// to the URL - or null (a popup, the top-level page). Not in the spec,
/// stated: step 4's violations name it as their element, so one whose
/// container is in the client's document fires at the container and bubbles
/// from there (CSP 5.5 step 3.1 sends one whose container is elsewhere to
/// the document). Blink's FrameLoader::StartNavigation passes the frame's
/// owner element to its javascript: URL inline check, and WPT listens on
/// the iframe (securitypolicyviolation/script-sample.html, "JavaScript URLs
/// in iframes").
///
/// Spec: https://w3c.github.io/webappsec-csp/#should-block-navigation-request
pub fn shouldJavascriptNavigationBeBlocked(
    allocator: std.mem.Allocator,
    csp_list: *const csp.CSPList,
    client: ?*runtime.Instance,
    container: ?*runtime.Instance,
    url: []const u8,
    navigation_type: csp.navigation_check.NavigationType,
    isValidUrl: *const fn (allocator: std.mem.Allocator, url: []const u8) bool,
) error{OutOfMemory}!trusted_types.PreNavigation {
    const reporter: ?Reporter = if (client) |global| reporterFor(global) else null;
    var with_element: ElementReporter = .{ .global = client, .element = container };
    // 1-3: require-trusted-types-for's pre-navigation check.
    const result = try trusted_types.javascriptUrlPreNavigationCheck(allocator, csp_list, client, url, isValidUrl);
    const current_url: []const u8 = switch (result) {
        .rewritten => |rewritten| rewritten,
        else => url,
    };
    const request = csp.navigation_check.NavigationRequest.ofSerialized(current_url);
    // 1-3: form-action's.
    var blocked = result == .blocked;
    if (csp.navigation_check.preNavigationChecks(csp_list, request, navigation_type, reporter) == .blocked) blocked = true;
    // 4. "If result is "Allowed"": the javascript: URL's inline check.
    if (!blocked and csp.navigation_check.javascriptUrlInlineChecks(csp_list, request, with_element.reporter()) == .blocked) blocked = true;
    // 5. Return result.
    if (!blocked) return result;
    if (result == .rewritten) allocator.free(result.rewritten);
    return .blocked;
}

/// A reporter for `global` (null: none) whose violations name `element`.
const ElementReporter = struct {
    global: ?*runtime.Instance,
    element: ?*runtime.Instance,

    fn reporter(self: *ElementReporter) ?Reporter {
        if (self.global == null) return null;
        return .{ .context = self, .report = &reportWithElement };
    }

    fn reportWithElement(context: *anyopaque, violation: *const Violation) void {
        const self: *ElementReporter = @ptrCast(@alignCast(context));
        var named = violation.*;
        if (named.element == null) named.element = self.element;
        reportViolation(self.global.?, &named);
    }
};

/// The javascript: URL's inline check against the TARGET's policies: the
/// CSP list of `target_window`'s document - the active document of the
/// navigable a javascript: URL is about to run in - for each policy the
/// inline check of type "navigation" upon `url`, each violation reported to
/// `target_window`. True when an enforced policy blocks it.
///
/// Not in the spec, stated: HTML "navigate to a javascript: URL" checks only
/// the initiator's policies (step 5, `shouldJavascriptNavigationBeBlocked`).
/// Chrome and Firefox check the target's as well, after the initiator's -
/// Blink's ScriptController::ExecuteJavaScriptURL asks the target window's
/// ContentSecurityPolicy::AllowInline(kNavigation) - and WPT asserts both and
/// that order (content-security-policy/navigation/to-javascript-parent-
/// initiated-child-csp.html, -check-csp-order.html); the spec gap is
/// whatwg/html#4651. Trusted Types' pre-navigation check stays the
/// initiator's alone (trusted-types/navigate-to-javascript-url-010.html).
/// A caller skips it when the target is the initiator: its list was just
/// checked.
pub fn shouldTargetBlockJavascriptUrl(target_window: *runtime.Instance, url: []const u8) bool {
    // A target whose document - or its policy container - cannot be found
    // fails closed (`documentCspList`).
    const document = windowDocument(target_window) orelse return true;
    const list = documentCspList(document);
    if (list.isEmpty()) return false;
    const request = csp.navigation_check.NavigationRequest.ofSerialized(url);
    return csp.navigation_check.javascriptUrlInlineChecks(list, request, reporterFor(target_window)) == .blocked;
}

/// `document`'s CSP list - its policy container's - for a decision against
/// it; csp.CSPList.unavailable when the container cannot be found (a
/// Document with no internal state), against which every decision is
/// "Blocked". A missing container used to read as "no policies" (`orelse
/// return false`), and every host check allowed what the document's real
/// policies might have blocked (lane leaks4's report). BORROWED for as long
/// as the document lives; the unavailable list is static.
pub fn documentCspList(document: *runtime.Instance) *const csp.CSPList {
    const container = policy_containers.of(document) orelse return &csp.CSPList.unavailable;
    return &container.csp_list;
}

/// The reporter for violations of `global`'s policies (a Window's or a
/// WorkerGlobalScope's). Its context is the global's REALM, which is never
/// reissued while its agent lives (a retired realm record stays), never the
/// global: a request carries its reporter for as long as it lives - cloned,
/// kept alive, re-targeted - and a realm that ended gave its Window's slot
/// back. The report resolves the global at use time (`report`), as every
/// realm holder does (lane winslot1, kind 11).
pub fn reporterFor(global: *runtime.Instance) Reporter {
    return .{ .context = global.ctx, .report = &report };
}

/// The reporter for violations of the policies of `realm`'s global, if the
/// realm has one.
pub fn reporterForRealm(realm: runtime.Context) ?Reporter {
    const record = realm.getRealm() orelse return null;
    const global: *runtime.Instance = @ptrCast(@alignCast(record.global_object orelse return null));
    return reporterFor(global);
}

/// A reporter for a global that can end before the reporter's last use: it
/// reports only while `global` is still the instance it was made for (its
/// slab generation unchanged) and its realm still runs.
///
/// A navigation's request holds one. Its client is the source document's
/// settings object (HTML "create navigation params by fetching": the source
/// snapshot params' fetch client), but the fetch's liveness follows the
/// navigable being navigated - so the source document, and its global, can
/// go while the fetch is in flight, and every redirect runs main fetch's
/// CSP check again. The holder keeps it at a fixed address for as long as a
/// request holds its `reporter()`.
pub const GuardedReporter = struct {
    global: *runtime.Instance,
    generation: u64,

    /// For violations of the policies of `realm`'s global - a document's
    /// relevant global, for its `ctx` - if the realm has one.
    pub fn forRealm(realm: runtime.Context) ?GuardedReporter {
        const record = realm.getRealm() orelse return null;
        const global: *runtime.Instance = @ptrCast(@alignCast(record.global_object orelse return null));
        return .{ .global = global, .generation = runtime.SlabAllocator.generationOf(global) };
    }

    pub fn reporter(self: *GuardedReporter) Reporter {
        return .{ .context = self, .report = &reportWhileAlive };
    }

    /// The global, while it is still the instance this was made for and its
    /// realm still runs - what every read of it goes through (lane winslot1,
    /// kind 10).
    pub fn liveGlobal(self: *const GuardedReporter) ?*runtime.Instance {
        if (runtime.SlabAllocator.generationOf(self.global) != self.generation) return null;
        if (!self.global.ctx.hasEngine()) return null;
        return self.global;
    }

    fn reportWhileAlive(context: *anyopaque, violation: *const Violation) void {
        const self: *GuardedReporter = @ptrCast(@alignCast(context));
        if (runtime.SlabAllocator.generationOf(self.global) != self.generation) return;
        if (!self.global.ctx.hasEngine()) return;
        reportViolation(self.global, violation);
    }
};

/// Report `violation` of `global`'s policy: §5.5 steps 1-3, the event in a
/// queued task. Nothing is reported when the task cannot be made.
pub fn reportViolation(global: *runtime.Instance, violation: *const Violation) void {
    reportViolationAt(global, violation, null);
}

/// `reportViolation`, for an element's inline content that starts at
/// `position` in the global's document: the violation's location when no
/// script is running (§2.4.1 step 2 finds none) - the parser blocking a
/// `<script>` or `<style>` it made.
fn reportViolationAt(global: *runtime.Instance, violation: *const Violation, position: ?csp.inline_check.Position) void {
    queueViolationTask(global, violation, position) catch |err| {
        log.debug("securitypolicyviolation not queued: {s}", .{@errorName(err)});
    };
}

fn report(context: *anyopaque, violation: *const Violation) void {
    const global = @import("global_settings.zig").liveGlobalOf(@ptrCast(@alignCast(context))) orelse return;
    reportViolation(global, violation);
}

/// CSP §4.2.5 / §5.5: a response-policy violation has no global and no
/// element, hence no event target. `sender` supplies only the task/fetch
/// transport. Deviation for §5.5's null-global gap: Chromium
/// AncestorThrottle::EvaluateFrameAncestors / network::ReportViolation use
/// an ancestor's transport but the blocked response's report data. Its URL,
/// origin and endpoints below are all copied before the response is freed.
pub fn reportNavigationResponse(sender: *runtime.Instance, violation: *const Violation, response: struct {
    url: []const u8,
    referrer: []const u8 = "",
    status: u16,
    endpoints: ?*fetch.internal.policy_container.Endpoints = null,
}) !void {
    if (!violation.policy.containsDirective("report-uri") and !violation.policy.containsDirective("report-to")) return;
    const allocator = sender.ctx.allocator;
    const task = try allocator.create(NavigationViolationTask);
    task.* = .{
        .allocator = allocator,
        .sender = sender,
        .generation = runtime.SlabAllocator.generationOf(sender),
    };
    var task_live = true;
    errdefer if (task_live) task.deinit();
    task.base_url = try allocator.dupe(u8, response.url);
    task.origin = try fetch.internal.origins.serializedOriginOf(allocator, response.url);
    const document_url = try csp.violation_events.stripUrlForReports(allocator, response.url);
    defer allocator.free(document_url);
    const referrer = try csp.violation_events.stripUrlForReports(allocator, response.referrer);
    defer allocator.free(referrer);
    const blocked_url = try csp.violation_events.blockedUri(allocator, violation.resource);
    defer allocator.free(blocked_url);
    const original_policy = try csp.parsing.serializePolicy(allocator, violation.policy);
    defer allocator.free(original_policy);
    const body: csp.violation_events.ReportBody = .{
        .document_url = document_url,
        .referrer = referrer,
        .blocked_url = blocked_url,
        .effective_directive = violation.effective_directive,
        .original_policy = original_policy,
        .disposition = violation.policy.disposition,
        .status_code = response.status,
    };
    // §5.5 step 4.1: report-to suppresses legacy delivery even with no
    // matching response endpoint. Never consult the sender's endpoints: the
    // report is queued for the response's (Reporting's queue for an
    // endpoint list with a URL and no settings object, which COOP's
    // navigation reports share).
    if (violation.policy.getDirective("report-to")) |directive| {
        const bytes = try body.serializeModern(allocator);
        defer allocator.free(bytes);
        task_live = false;
        task.deinit();
        return reporting.queueForEndpoint(sender, .{
            .type = "csp-violation",
            .url = response.url,
            .destination = reporting.reportDestination(directive),
            .body_json = bytes,
            .endpoints = response.endpoints,
        });
    } else if (violation.policy.getDirective("report-uri")) |directive| {
        task.legacy = try body.serializeLegacy(allocator);
        for (directive.value.expressions.items) |expr| try task.addEndpoint(expr.raw_value);
    }
    if (sender.ctx.getOptionalEventLoop()) |loop| {
        // CSP "report a violation" step 3 queues a task but names no task source
        // (specs/w3c/webappsec-csp.md:2088); HTML 8.1.7.5: "pick one of the generic task sources
        // that sounds most applicable".
        loop.queueTask(.{ .callback = NavigationViolationTask.run, .context = task, .drop = NavigationViolationTask.drop, .source = .dom_manipulation });
        return; // queueTask owns task even when it drops it synchronously.
    }
    // Without a task boundary, a finder must not re-enter the fetch pump.
    task.deinit();
}

const NavigationViolationTask = struct {
    allocator: std.mem.Allocator,
    sender: *runtime.Instance,
    generation: u64,
    base_url: []const u8 = "",
    origin: []const u8 = "",
    legacy: []const u8 = "",
    endpoints: std.ArrayListUnmanaged([]const u8) = .empty,

    fn addEndpoint(self: *NavigationViolationTask, borrowed: []const u8) !void {
        const owned = try self.allocator.dupe(u8, borrowed);
        errdefer self.allocator.free(owned);
        try self.endpoints.append(self.allocator, owned);
    }

    fn deinit(self: *NavigationViolationTask) void {
        const allocator = self.allocator;
        allocator.free(self.base_url);
        allocator.free(self.origin);
        allocator.free(self.legacy);
        for (self.endpoints.items) |endpoint| allocator.free(endpoint);
        self.endpoints.deinit(allocator);
        allocator.destroy(self);
    }

    fn drop(context: ?*anyopaque) void {
        const self: *NavigationViolationTask = @ptrCast(@alignCast(context.?));
        self.deinit();
    }

    fn run(context: ?*anyopaque) void {
        const self: *NavigationViolationTask = @ptrCast(@alignCast(context.?));
        defer self.deinit();
        if (runtime.SlabAllocator.generationOf(self.sender) != self.generation) return;
        if (!self.sender.ctx.hasEngine()) return;
        engine.runTaskInRealm(self.sender.ctx, steps, self) catch {};
    }

    fn steps(context: ?*anyopaque) void {
        const self: *NavigationViolationTask = @ptrCast(@alignCast(context.?));
        // The legacy report-uri delivery; report-to's went to
        // reporting.queueForEndpoint.
        if (self.endpoints.items.len == 0) return;
        var client = @import("global_settings.zig").requestClient(self.sender) catch return;
        defer client.deinit();
        for (self.endpoints.items) |token| {
            const endpoint = (reporting.parseEndpoint(self.sender, token, self.base_url) catch continue) orelse continue;
            defer self.allocator.free(endpoint);
            const request = reporting.legacyRequest(self.allocator, endpoint, self.legacy, client.request) catch continue;
            request.setOrigin(self.origin) catch {
                request.deinit();
                continue;
            };
            _ = @import("keepalive_fetch.zig").send(self.sender, request, .{ .load = .ping }) catch {};
        }
    }
};

/// What the queued task fires, copied out of the violation and its global
/// when the violation happens: by the time the task runs the policy may be
/// gone (a request's clone of its client's container is), and the
/// document's URL may have moved on.
const ViolationTask = struct {
    allocator: std.mem.Allocator,
    global: *runtime.Instance,
    global_generation: u64,
    /// CSP §5.5 step 3 keeps its element until the queued task runs. Blink's
    /// ExecutionContextCSPDelegate::DispatchViolationEvent uses WrapPersistent
    /// for this same edge. The generation remains a realm-teardown guard.
    element: ?*runtime.Instance,
    element_generation: u64,
    element_hold: ?engine.Owned = null,
    document_uri: []const u8,
    referrer: []const u8,
    blocked_uri: []const u8,
    effective_directive: []const u8,
    original_policy: []const u8,
    sample: []const u8,
    disposition: enums.SecurityPolicyViolationEventDisposition,
    status_code: u16,
    /// §2.4.1 step 2: the running script's URL, stripped for reports, and
    /// position; "" and 0 when no script was running.
    source_file: []const u8 = "",
    line_number: u32 = 0,
    column_number: u32 = 0,
    /// §5.5 step 3.4: snapshot the reporting directive with the violation,
    /// before the request's policy clone or the document can disappear.
    report_uris: []const []const u8 = &.{},
    report_base_url: []const u8 = "",
    report_to: ?[]const u8 = null,

    fn deinit(self: *ViolationTask) void {
        const allocator = self.allocator;
        if (self.element_hold) |held| held.release();
        for ([_][]const u8{ self.document_uri, self.referrer, self.blocked_uri, self.effective_directive, self.original_policy, self.sample, self.source_file }) |owned| {
            allocator.free(owned);
        }
        for (self.report_uris) |endpoint| allocator.free(endpoint);
        allocator.free(self.report_uris);
        allocator.free(self.report_base_url);
        if (self.report_to) |destination| allocator.free(destination);
        allocator.destroy(self);
    }

    fn run(data: ?*anyopaque) void {
        const self: *ViolationTask = @ptrCast(@alignCast(data.?));
        defer self.deinit();
        // The global can go while the task waits; a realm that has gone runs
        // nothing.
        if (runtime.SlabAllocator.generationOf(self.global) != self.global_generation) return;
        if (!self.global.ctx.hasEngine()) return;
        engine.runTaskInRealm(self.global.ctx, steps, self) catch {};
    }

    fn drop(data: ?*anyopaque) void {
        const self: *ViolationTask = @ptrCast(@alignCast(data.?));
        self.deinit();
    }

    /// §5.5 step 3's steps, in the global's realm.
    fn steps(data: ?*anyopaque) void {
        const self: *ViolationTask = @ptrCast(@alignCast(data.?));
        if (self.eventTarget()) |at| {
            self.fire(at) catch |err| log.debug("securitypolicyviolation not fired: {s}", .{@errorName(err)});
        }
        if (runtime.SlabAllocator.generationOf(self.global) != self.global_generation or !self.global.ctx.hasEngine()) return;
        // §5.5 steps 3.4-3.5 follow the event within this task. Missing an
        // event target must not suppress reporting, and starting a fetch
        // synchronously in reportViolation could re-enter the network pump.
        self.sendReports() catch |err| log.debug("CSP report not sent: {s}", .{@errorName(err)});
    }

    fn body(self: *const ViolationTask) csp.violation_events.ReportBody {
        return .{
            .document_url = self.document_uri,
            .referrer = self.referrer,
            .blocked_url = self.blocked_uri,
            .effective_directive = self.effective_directive,
            .original_policy = self.original_policy,
            .sample = self.sample,
            .disposition = if (self.disposition == ._enforce_) .enforce else .report,
            .status_code = self.status_code,
            .source_file = if (self.source_file.len > 0) self.source_file else null,
            .line_number = self.line_number,
            .column_number = self.column_number,
        };
    }

    fn sendReports(self: *ViolationTask) !void {
        // §5.5 steps 3.4-3.5 belong to the queued task. A bare realm's
        // synchronous event fallback is no network-pump boundary: without
        // a loop, drop delivery rather than start AsyncFetch in the finder.
        if (self.global.ctx.getOptionalEventLoop() == null) return;
        if (self.report_to) |destination| {
            // §5.5 step 3.5. Gecko nsCSPContext::SendReports and WebKit
            // ContentSecurityPolicy::reportViolation likewise require
            // report-to for observers; Blink also observes legacy reports
            // (ExecutionContextCSPDelegate::PostViolationReport), a 2-1 split.
            const bytes = try self.body().serializeModern(self.allocator);
            defer self.allocator.free(bytes);
            try reporting.generate(self.global, "csp-violation", destination, self.document_uri, bytes);
            return;
        }
        if (self.report_uris.len == 0) return;
        const bytes = try self.body().serializeLegacy(self.allocator);
        defer self.allocator.free(bytes);
        for (self.report_uris) |token| {
            // §5.5 step 3.4.2.1-2: a URL that cannot be parsed is skipped,
            // without preventing delivery to the other endpoints.
            const endpoint = (reporting.parseEndpoint(self.global, token, self.report_base_url) catch continue) orelse continue;
            defer self.allocator.free(endpoint);
            reporting.sendLegacy(self.global, endpoint, bytes) catch continue;
        }
    }

    /// Steps 3.1-3.2: the target.
    fn eventTarget(self: *ViolationTask) ?*runtime.Instance {
        const document = windowDocument(self.global);
        var element = self.element;
        if (element) |e| {
            if (runtime.SlabAllocator.generationOf(e) != self.element_generation) element = null;
        }
        // 3.1. "If target is not null, and global is a Window, and target's
        // shadow-including root is not global's associated Document, set
        // target to null."
        if (element) |e| {
            if (document) |d| {
                const root = shadowIncludingRoot(e);
                if (root == null or root.? != d) element = null;
            }
        }
        if (element) |e| return e;
        // 3.2. "If target is null: set target to violation's global object;
        // if target is a Window, set target to its associated Document."
        return document orelse self.global;
    }

    /// Step 3.3: "fire an event named securitypolicyviolation that uses the
    /// SecurityPolicyViolationEvent interface at target", bubbles and
    /// composed true, its attributes from the violation.
    fn fire(self: *ViolationTask, at: *runtime.Instance) !void {
        const init: dictionaries.SecurityPolicyViolationEventInit = .{
            .base = .{ .bubbles = true, .composed = true },
            .documentURI = self.document_uri,
            .referrer = self.referrer,
            .blockedURI = self.blocked_uri,
            // "Both effectiveDirective and violatedDirective are the same
            // value."
            .effectiveDirective = runtime.DOMString.initInterned(self.effective_directive),
            .violatedDirective = runtime.DOMString.initInterned(self.effective_directive),
            .originalPolicy = runtime.DOMString.initInterned(self.original_policy),
            .sourceFile = self.source_file,
            .sample = runtime.DOMString.initInterned(self.sample),
            .disposition = self.disposition,
            .statusCode = self.status_code,
            .lineNumber = self.line_number,
            .columnNumber = self.column_number,
        };
        const event = try interfaces.SecurityPolicyViolationEvent.call_constructor(
            self.global.ctx,
            runtime.DOMString.initInterned("securitypolicyviolation"),
            webidl.Opt(dictionaries.SecurityPolicyViolationEventInit).passed(init),
        );
        // A listener can keep the event; its wrapper then owns it.
        const generation = runtime.SlabAllocator.generationOf(event);
        defer event.releaseIfUnwrapped(generation);
        _ = try fire_event.dispatchTrusted(at, event);
    }
};

/// DOM "shadow-including root": `node`'s root's host's shadow-including
/// root when its root is a shadow root, else its root. Walked here through
/// ShadowRoot's host: Node.getRootNode({composed: true}) does not cross a
/// shadow root yet (its TODO), so an element in a shadow tree read as
/// disconnected and its violation went to the document
/// (securitypolicyviolation/targeting-for-inline-style-in-shadow-dom.html).
fn shadowIncludingRoot(node: *runtime.Instance) ?*runtime.Instance {
    var current = node;
    // A chain of shadow roots is a handful deep; the bound only stops a
    // corrupt tree from looping here.
    var depth: usize = 0;
    while (depth < 64) : (depth += 1) {
        const root = interfaces.Node.call_getRootNode(current, webidl.Opt(dictionaries.GetRootNodeOptions).passed(.{})) catch return null;
        // A root that is no shadow root has no host: it is the answer.
        current = interfaces.ShadowRoot.get_host(root) catch return root;
    }
    return null;
}

/// The Window `global`'s associated Document, or null for any other global.
fn windowDocument(global: *runtime.Instance) ?*runtime.Instance {
    if (!std.mem.eql(u8, global.vtable.name, "Window")) return null;
    return interfaces.Window.get_document(global) catch null;
}

/// §5.5 steps 1-3: copy what the event needs, then queue the task.
fn queueViolationTask(global: *runtime.Instance, violation: *const Violation, position: ?csp.inline_check.Position) !void {
    const allocator = global.ctx.allocator;
    const task = try allocator.create(ViolationTask);
    task.* = .{
        .allocator = allocator,
        .global = global,
        .global_generation = runtime.SlabAllocator.generationOf(global),
        .element = if (violation.element) |e| @ptrCast(@alignCast(e)) else null,
        .element_generation = 0,
        .document_uri = "",
        .referrer = "",
        .blocked_uri = "",
        .effective_directive = "",
        .original_policy = "",
        .sample = "",
        .disposition = switch (violation.policy.disposition) {
            .enforce => ._enforce_,
            .report => ._report_,
        },
        .status_code = 0,
    };
    errdefer task.deinit();
    if (task.element) |e| {
        task.element_generation = runtime.SlabAllocator.generationOf(e);
        if (e.ctx.hasEngine()) task.element_hold = try engine.retainValue(e.ctx, .{ .instance = e });
    }

    // §5.5 step 3.4.1: report-to suppresses report-uri by its presence,
    // including an empty report-to value or a group with no endpoint.
    if (violation.policy.getDirective("report-to")) |directive| {
        task.report_to = try allocator.dupe(u8, reporting.reportDestination(directive));
    } else {
        if (violation.policy.getDirective("report-uri")) |directive| {
            var endpoints: std.ArrayListUnmanaged([]const u8) = .empty;
            errdefer {
                for (endpoints.items) |endpoint| allocator.free(endpoint);
                endpoints.deinit(allocator);
            }
            for (directive.value.expressions.items) |expression| {
                const endpoint = try allocator.dupe(u8, expression.raw_value);
                errdefer allocator.free(endpoint);
                try endpoints.append(allocator, endpoint);
            }
            task.report_uris = try endpoints.toOwnedSlice(allocator);
            // Deviation from CSP 5.5's violation-URL base: inherited blob
            // workers keep the policy's delivery base. Chromium's
            // ParseReportDirective resolves endpoints at delivery; WebKit
            // uses m_protectedURL. Chrome and Firefox pass the blob-worker
            // report assertions with root-relative report-uri (row 46 Q11).
            task.report_base_url = try allocator.dupe(u8, violation.policy.delivery_url orelse global.ctx.documentUrl() orelse "");
        }
    }

    // documentURI: §5.4 on the violation's url, the global's URL.
    const url = global.ctx.documentUrl() orelse "";
    task.document_uri = try csp.violation_events.stripUrlForReports(allocator, url);
    // statusCode: stated above.
    task.status_code = if (std.mem.startsWith(u8, url, "http:") or std.mem.startsWith(u8, url, "https:")) 200 else 0;
    // referrer: §2.4.1 step 3, a Window's document's referrer, stripped.
    if (windowDocument(global)) |document| {
        const referrer = interfaces.Document.get_referrer(document) catch "";
        defer if (referrer.len > 0) allocator.free(referrer);
        if (referrer.len > 0) task.referrer = try csp.violation_events.stripUrlForReports(allocator, referrer);
    }
    // Use the settings origin, not the document URL: about:blank and srcdoc
    // can inherit a tuple origin, and sandboxed documents can have an opaque
    // one. Only frame/object reports need this additional privacy check.
    if (std.mem.eql(u8, violation.effective_directive, "frame-src") or
        std.mem.eql(u8, violation.effective_directive, "object-src"))
    {
        const settings = @import("global_settings.zig").of(global);
        const origin = if (settings) |s| try s.origin(global) else try allocator.dupe(u8, "null");
        defer allocator.free(origin);
        task.blocked_uri = try csp.violation_events.blockedUriForPolicy(allocator, violation.resource, violation.effective_directive, origin);
    } else {
        task.blocked_uri = try csp.violation_events.blockedUri(allocator, violation.resource);
    }
    task.effective_directive = try allocator.dupe(u8, violation.effective_directive);
    task.original_policy = try csp.parsing.serializePolicy(allocator, violation.policy);
    task.sample = try allocator.dupe(u8, violation.sample);
    // §2.4.1 step 2: "If the user agent is currently executing script, and
    // can extract a source file's URL, line number, and column number from
    // the global, set violation's source file, line number, and column
    // number accordingly" - the script running in the global's agent, now,
    // as the violation is made.
    const running: ?engine.ScriptLocation = if (global.ctx.agent) |agent| engine.runningScriptLocation(agent, allocator) catch null else null;
    if (running) |location| {
        defer location.deinit(allocator);
        task.source_file = try csp.violation_events.sourceFileForReports(allocator, location.url);
        task.line_number = location.line;
        task.column_number = location.column;
    } else if (violation.location) |carried| {
        // No script is running: the violation's finder carried the location
        // of the script that started what it checked - a request "update
        // the image data" made in its microtask, after the script that set
        // `src` returned (fetch.internal.InternalRequest
        // .csp_violation_location). Firefox and Safari report it: Gecko's
        // ImageLoadTask installs its queuing location as
        // JSCallingLocation::AutoFallback, which Get() answers when no
        // script runs; Chrome reports none (golden rule 2, by mechanism).
        task.source_file = try csp.violation_events.sourceFileForReports(allocator, carried.url);
        task.line_number = carried.line;
        task.column_number = carried.column;
    } else if (position) |at| {
        // No script is running: the parser is blocking an element it made.
        // The violation is located where the element's content starts in
        // the document - Blink's SourceLocation::Capture, which takes the
        // stack when script runs and else the context URL and line it is
        // given (ContentSecurityPolicy::AllowInline's). All three browsers
        // report it (blockeduri-inline.html 15:9;
        // targeting-for-inline-script-without-nonce.html 20:21;
        // targeting-for-inline-style.html 20:20).
        task.source_file = try csp.violation_events.sourceFileForReports(allocator, url);
        task.line_number = at.line;
        task.column_number = at.column;
    }

    // 3. "Queue a task": on the global's event loop - a window's, or a
    // worker's own (every worker runs its own loop on its own thread).
    // CSP "report a violation" step 3 queues a task but names no task source
    // (specs/w3c/webappsec-csp.md:2088); HTML 8.1.7.5: "pick one of the generic task sources
    // that sounds most applicable". A global task given the violation's global
    // (runtime.global_tasks; lane queuetask1): a removed frame's is dropped.
    if (runtime.global_tasks.queueGlobalTask(global, .dom_manipulation, ViolationTask.run, task, ViolationTask.drop)) |_| return else |_| {}
    // None (a bare realm, a unit test's): the realm is in its event loop's
    // step already, a task boundary - fire now.
    ViolationTask.run(task);
}
