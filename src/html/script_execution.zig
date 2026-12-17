//! Script Execution Module
//!
//! Implements the "prepare the script element" and "execute the script element"
//! algorithms from HTML Standard §4.12.1.1.
//!
//! Spec: https://html.spec.whatwg.org/multipage/scripting.html#script-processing-model
//!
//! This module provides the bridge between the HTML parser and the JavaScript
//! engine (the `engine` protocol) for executing inline and external scripts.
//!
//! ## Reaching the objects it works on (AGENTS.md "The impls boundary")
//!
//! No impl is referenced here. IDL members go through their interfaces
//! (`interfaces.Node`, `interfaces.Element`, ...). State with no IDL member
//! goes through the hook its owner installs: a script element's
//! processing-model state through `script_element.zig` (HTMLScriptElement), a
//! Document's script lists, currentScript and the rest through
//! `dom.document_scripts`, its module and import maps through
//! `dom.document_modules` (Document), an element's attributes through
//! `dom.element_attributes` (Element).

const std = @import("std");
const invariant = @import("invariant");

const log = std.log.scoped(.script_execution);
const runtime = @import("runtime");
const webidl = @import("webidl");

// The JavaScript engine, through its protocol: running scripts, realms.
const engine = @import("engine");

// Module script loading: the module map, graph fetching, linking, running.
const module_script = @import("module_script.zig");

// The request the script fetches build.
const script_request = @import("script_request.zig");

// "Report an exception": where a script's uncaught exception goes.
const report_exception = @import("report_exception.zig");

// WebIDL interfaces - every IDL member this module uses
const interfaces = @import("interfaces");

// Interface types used in this module
const HTMLScriptElement = interfaces.HTMLScriptElement;
const Document = interfaces.Document;
const Node = interfaces.Node;
const Element = interfaces.Element;
const Text = interfaces.Text;
const CharacterData = interfaces.CharacterData;

// A script element's processing-model state - parser document, already
// started, type, result - reached through the hook the HTMLScriptElement impl
// installs (Blink's ScriptLoader, WebKit's ScriptElement).
const script_element_state = @import("script_element.zig");
const ScriptElementState = script_element_state.State;
const ScriptType = script_element_state.ScriptType;
const ScriptResult = script_element_state.ScriptResult;
const ClassicScript = script_element_state.ClassicScript;

// Infra primitives
const infra = @import("infra");

// Fetch for external scripts
const fetch = @import("fetch");
const dom = @import("dom");

// Content Security Policy
const csp = @import("csp");

// html_core, reached as a module
const html_core = @import("html_core");
const script_encodings = html_core.parser.encoding_sniffing;

// A Document's script state - its script lists, currentScript, the
// ignore-destructive-writes counter, what the model asks of it - and its
// module and import maps: no IDL member reaches them, so Document installs
// these hooks (Blink's and WebKit's Document-owned ScriptRunner, Blink's
// Modulator).
const document_scripts = dom.document_scripts;
const document_modules = dom.document_modules;

pub const ScriptExecutionError = error{
    InvalidScriptElement,
    ScriptingDisabled,
    DocumentMismatch,
    ParseError,
    NetworkError,
    SecurityError,
    AlreadyStarted,
    NotConnected,
    OutOfMemory,
};

/// An embedder's loader for the external classic scripts a parser prepares:
/// given the src attribute's value, their source (allocated with `allocator`),
/// or null for a network error. The WPT runner has one, which serves
/// testharness.js once. A parser passes it to its "prepare the script
/// element" call (`prepareScriptElementWithLoader`), and prepare consults it
/// at its fetch step - never before: prefetching at the end tag fetched
/// scripts that prepare then declined to run (html/syntax/speculative-parsing/
/// generated/document-write/script-src-unsupported-type).
///
/// It serves only the script the parser is preparing. Preparing that script
/// can run script - a parser-inserted inline script executes inside its
/// prepare - which inserts and prepares other script elements, and those are
/// fetched as any script-inserted script is: relative to the document base
/// URL, data: URLs included. A parameter of that one prepare gives them
/// nothing; a thread-local set around the call gave it to all of them
/// (docs/lessons/architecture-state-set-around-a-call-is-seen-by-everything-it-runs.md).
pub const ParserScriptLoader = struct {
    context: ?*anyopaque,
    load: *const fn (context: ?*anyopaque, src: []const u8) ?[]const u8,
    allocator: std.mem.Allocator,
    /// The parser has an owned driver that can suspend on a blocking fetch.
    can_suspend: bool = false,
};

/// "Prepare the script element" for a parser whose embedder loads its
/// external classic scripts with `loader`.
pub fn prepareScriptElementWithLoader(
    allocator: std.mem.Allocator,
    script_element: *runtime.Instance,
    loader: ?ParserScriptLoader,
) ScriptExecutionError!bool {
    return prepareScriptElementFor(allocator, script_element, loader);
}

/// An external classic script's source, owned by `allocator`: the
/// embedder's loader for the parser preparing it, when it has one and it
/// answers, else "fetch a classic script" for `url` - a data: URL, which the
/// WPT runner's loader resolves as a path (html/semantics/scripting-1/
/// the-script-element/data-url.html), is fetched. Null body: a network error.
const FetchedSource = struct {
    body: ?[]const u8,
    final_url: ?[]const u8 = null,
    allocator: std.mem.Allocator,
    /// The script's muted errors ("fetch a classic script" step 5.5).
    muted: bool = false,

    fn deinit(self: *FetchedSource) void {
        if (self.body) |b| self.allocator.free(b);
        if (self.final_url) |url| self.allocator.free(url);
        self.body = null;
        self.final_url = null;
    }
};

fn fetchClassicScriptSource(allocator: std.mem.Allocator, loader: ?ParserScriptLoader, script_element: *runtime.Instance, document: ?*runtime.Instance, src: []const u8, url: []const u8, encoding: script_encodings.Encoding) FetchedSource {
    if (embedderScriptSource(loader, src)) |answered| return answered;
    return networkClassicScriptSource(allocator, script_element, document, url, encoding);
}

/// The answer for `src` of the embedder's loader of the parser preparing the
/// script, when it has one and it answers.
fn embedderScriptSource(loader_or_null: ?ParserScriptLoader, src: []const u8) ?FetchedSource {
    const loader = loader_or_null orelse return null;
    const body = loader.load(loader.context, src) orelse return null;
    return .{ .body = body, .allocator = loader.allocator };
}

/// "Fetch a classic script" for `url`, synchronously, without asking the
/// embedder's loader.
fn networkClassicScriptSource(allocator: std.mem.Allocator, script_element: *runtime.Instance, document: ?*runtime.Instance, url: []const u8, encoding: script_encodings.Encoding) FetchedSource {
    var fetch_result = fetchClassicScript(allocator, script_element, document, url, encoding);
    const body = fetch_result.body;
    const final_url = fetch_result.final_url;
    fetch_result.body = null;
    fetch_result.final_url = null;
    fetch_result.deinit(allocator);
    return .{ .body = body, .final_url = final_url, .allocator = allocator, .muted = fetch_result.muted };
}

/// Prepare the script element
/// Spec: https://html.spec.whatwg.org/multipage/scripting.html#prepare-the-script-element
///
/// This is the main entry point for script preparation. It determines the script type,
/// validates preconditions, and either immediately executes (for inline classic scripts)
/// or queues the script for later execution.
///
/// Returns true if the script was prepared successfully and may need execution,
/// false if preparation was aborted.
pub fn prepareScriptElement(
    allocator: std.mem.Allocator,
    script_element: *runtime.Instance,
) ScriptExecutionError!bool {
    return prepareScriptElementFor(allocator, script_element, null);
}

/// "Prepare the script element", with `loader` the embedder's loader of the
/// parser preparing it, if any (ParserScriptLoader).
fn prepareScriptElementFor(
    allocator: std.mem.Allocator,
    script_element: *runtime.Instance,
    loader: ?ParserScriptLoader,
) ScriptExecutionError!bool {
    // Only an HTML script element has the state this algorithm runs on; its
    // callers - the element's insertion, children changed and attribute
    // change steps, and the parsers' script end tag - never pass another.
    const state = script_element_state.of(script_element) orelse return false;

    // Step 1: If el's already started is true, then return
    if (state.already_started) {
        return false;
    }

    // SVG 2 5.5.1: "Within a use-element shadow tree, script elements are
    // inert (do not execute)" - an instance, or a script put there. Gecko
    // returns here, before the algorithm changes anything
    // (ScriptElement::MaybeProcessScript: IsInSVGUseShadowTree; firefox
    // 8f4b9076fe39); no HTML element is instanced (dom.svg_use_shadow
    // isLeftOut), so this one was inserted by script, which Chrome 157 runs
    // and Firefox 161 does not (crane/useclone1-use-instances-svg-subtree.html):
    // the spec and Firefox (ruling useclone1-1).
    if (dom.svg_use_shadow.isInUseTree(script_element)) return false;

    // Step 2: Let parser document be el's parser document
    const parser_document = state.parser_document;

    // Step 3: Set el's parser document to null
    state.parser_document = null;

    // Where an inline script's text starts in its document, for what it
    // throws and a CSP violation to report: the parser's position after its
    // start tag, when the parser prepares it - none otherwise (Blink's
    // HTMLParserScriptRunner passes PrepareScript the parser's TextPosition,
    // every other caller MinimumPosition).
    const start: ?engine.SourcePosition = if (parser_document != null) state.start else null;

    // Steps 4-5 (whatwg/html "HTML streaming methods", the intended
    // document): "Let intendedDocument be el's intended document. Set el's
    // intended document to null." A document gone since (a streaming
    // parser's script target) is no document the element is in.
    const intended_document: ?*runtime.Instance = if (state.intended_document) |document|
        (if (runtime.SlabAllocator.generationOf(document) == state.intended_document_generation) document else null)
    else
        null;
    const had_intended_document = state.intended_document != null;
    state.intended_document = null;

    // Step 6: If parser document is non-null and el does not have an async attribute,
    // then set el's force async to true
    if (parser_document != null and !hasAsyncAttribute(script_element)) {
        // The parser cleared this flag when it created the element. Restore
        // it before the empty-source and unsupported-type returns: a later
        // mutation prepares such an element as a script-inserted async one.
        state.force_async = true;
    }

    // Step 5 (Trusted Types 4.1.2.7): "Execute the Prepare the script text
    // algorithm on el. If that algorithm threw an error, then return."
    // Step 6: "Let source text be el's script text value."
    const source_text = prepareTheScriptText(allocator, script_element, "HTMLScriptElement text") catch |err| {
        if (err == error.OutOfMemory) return ScriptExecutionError.OutOfMemory;
        return false; // Abort on other errors
    } orelse return false;
    defer allocator.free(source_text);

    // Step 6: If el has no src attribute, and source text is empty, then return
    if (!hasSrcAttribute(script_element) and source_text.len == 0) {
        return false;
    }

    // Step 7: If el is not connected, then return
    if (!isConnected(script_element)) {
        return false;
    }

    // Steps 8-13: Determine script type from type attribute
    const script_type = determineScriptType(script_element);
    if (script_type == .null) {
        // Step 13: Otherwise, return (no script is executed)
        return false;
    }

    // Step 14: If parser document is non-null, set el's parser document back
    // and set force_async to false
    if (parser_document) |pd| {
        state.parser_document = pd;
        state.force_async = false;
    }

    // Step 15: Set el's already started to true
    state.already_started = true;

    // Step 16: Set el's preparation-time document to its node document
    const node_document = getNodeDocument(script_element);
    state.preparation_time_document = node_document;
    state.preparation_time_document_generation = if (node_document) |doc| runtime.SlabAllocator.generationOf(doc) else 0;

    // Step 19: "If intendedDocument is non-null and intendedDocument is not
    // el's preparation-time document, then return." It replaces the check
    // of the parser document against the preparation-time document: a
    // streaming parser's scripts have its private Document as their parser
    // document and the live document as their intended one.
    if (had_intended_document and (intended_document == null or intended_document.? != node_document)) {
        return false;
    }

    // Step 18: If scripting is disabled for el, then return
    if (node_document) |doc| {
        if (!scriptingEnabled(doc)) {
            return false;
        }
    }

    // Step 19: If el has a nomodule attribute and type is "classic", return
    if (script_type == .classic and hasNoModuleAttribute(script_element)) {
        return false;
    }

    // Step 20: Let cspType be "script" if type is classic/module, "import map" if importmap
    // Step 21: CSP check for inline scripts
    // Spec: https://www.w3.org/TR/CSP3/ §6.7.3
    //
    // For inline scripts, we need to check:
    // - 'unsafe-inline' keyword (only if no nonce/hash in directive)
    // - Nonce matching (nonce attribute)
    // - Hash matching (computed from source text)
    if (!hasSrcAttribute(script_element)) {
        // This is an inline script: "if el does not have a src content
        // attribute, and the Should element's inline behavior be blocked by
        // Content Security Policy? algorithm returns "Blocked" when given
        // el, "script", and source text, then return" (CSP 4.2.3; nonces,
        // hashes and 'strict-dynamic' are csp.inline_check's).
        if (node_document != null) {
            // CSP 6.7.3.1 "Is element nonceable?": one with a nonce
            // attribute; steps 2-3 - the scan of a script's attributes for
            // "<script" and the like, the parser's duplicate-attribute
            // record - are csp_violations.shouldBlockInline's.
            // A violation reports the script's start in its document when no
            // script is running - the parser blocking it (Blink's
            // ContentSecurityPolicy::AllowInline context line;
            // blockeduri-inline.html 15:9, all three browsers).
            const nonce = getNonceAttribute(script_element);
            if (dom.csp_violations.shouldBlockInline(script_element, .script, source_text, .{
                .nonce = if (nonce.len > 0) nonce else null,
                .parser_inserted = parser_document != null,
                .position = if (start) |at| .{ .line = at.line, .column = at.column } else null,
            })) {
                log.debug("CSP blocked inline script", .{});
                return false;
            }
        }
    }

    // Step 22: Handle obsolete event/for attributes for classic scripts
    if (script_type == .classic) {
        if (hasEventAttribute(script_element) and hasForAttribute(script_element)) {
            const for_attr = getForAttribute(script_element);
            const event_attr = getEventAttribute(script_element);

            const trimmed_for = std.mem.trim(u8, for_attr, " \t\n\r\x0c");
            const trimmed_event = std.mem.trim(u8, event_attr, " \t\n\r\x0c");

            // If for is not "window", return
            if (!std.ascii.eqlIgnoreCase(trimmed_for, "window")) {
                return false;
            }

            // If event is not "onload" or "onload()", return
            if (!std.ascii.eqlIgnoreCase(trimmed_event, "onload") and
                !std.ascii.eqlIgnoreCase(trimmed_event, "onload()"))
            {
                return false;
            }
        }
    }

    // Step 25: retain a classic script's credentials mode at preparation.
    // Module preparation reads it when it creates the graph's fetch options.
    const credentials_mode = if (script_type == .classic) scriptCredentialsMode(script_element) else .same_origin;

    // Set the script type
    state.script_type = script_type;

    // Host allocation failure must not leave a prepared element's delay
    // behind. Preparation callbacks can end its realm, so save it before
    // using the element again on an error path.
    const preparation_realm = script_element.ctx;
    const preparation_had_engine = preparation_realm.hasEngine();
    const preparation_generation = runtime.SlabAllocator.generationOf(script_element);
    errdefer {
        if ((!preparation_had_engine or preparation_realm.hasEngine()) and
            runtime.SlabAllocator.generationOf(script_element) == preparation_generation)
        {
            if (script_element_state.of(script_element)) |current| {
                if (current.preparation_time_document) |document| {
                    discardUndeliveredScript(script_element, preparation_generation, document, current.preparation_time_document_generation);
                }
            }
        }
    }

    // Step 33: If el has a src content attribute
    if (hasSrcAttribute(script_element)) {
        // Step 33.1: an external import map or speculation rule set is not
        // supported - queue an element task to fire error at el, and return.
        if (script_type == .importmap or script_type == .speculationrules) {
            queueErrorEventTask(script_element);
            return false;
        }

        // Step 33.2: Let src be the value of el's src attribute.
        const src = getSrcAttribute(script_element);

        // Step 33.3: If src is the empty string, queue an element task to fire
        // error at el, and return.
        if (src.len == 0) {
            queueErrorEventTask(script_element);
            return false;
        }

        // Step 33.4: Set el's from an external file to true.
        state.from_external_file = true;

        // Step 33.5: Let url be the result of encoding-parsing a URL given src,
        // relative to el's node document.
        const base_url = documentBaseUrlAlloc(allocator, node_document, script_element) orelse
            return ScriptExecutionError.OutOfMemory;
        defer allocator.free(base_url);
        // With the node document's character encoding for the query, as
        // all three browsers encode it (html/syntax/speculative-parsing
        // document-write/meta-charset-script-src: Chrome 157, Firefox 160 and
        // Safari 27.2 send a windows-1252 document's U+011E as "&#286;") -
        // and as the speculative HTML parser does, whose request the element's
        // must equal to take it over.
        const parsed_url = (dom.encoding_parse.encodingParseAndSerializeAgainst(script_element.ctx.allocator, script_element, src, base_url) catch null) orelse {
            // Step 33.6: If url is failure, queue an element task to fire error
            // at el, and return.
            queueErrorEventTask(script_element);
            return false;
        };
        defer script_element.ctx.allocator.free(parsed_url);

        // The element keeps its own copy: the script result points at it, and
        // a deferred or async script runs long after this frame has returned.
        const script_url = state.setScriptUrl(parsed_url) catch
            return ScriptExecutionError.OutOfMemory;
        // And the request URL, which no redirect replaces: the script's
        // resource name (State.request_url).
        state.setRequestUrl(parsed_url) catch return ScriptExecutionError.OutOfMemory;

        // Prepare 33.7: potentially render-blocking external scripts block
        // before fetching. 33.9: capture the fetch's blocking classification.
        if (isPotentiallyRenderBlocking(script_element)) try dom.document_rendering.block(script_element);
        // Chrome alone ships renderBlockingStatus: Blink's ScriptLoader
        // (core/script/script_loader.cc) preserves explicit render tokens
        // independently of document membership. Keep the implicit body case
        // non-blocking, as HTMLPreloadScanner (core/html/parser/
        // html_preload_scanner.cc) and ResourceFetcher (platform/loader/fetch/
        // resource_fetcher.cc) distinguish it from kBlocking.
        state.fetch_render_blocking = dom.document_rendering.isRenderBlocking(script_element) or
            dom.document_rendering.hasRenderToken(getAttribute(script_element, "blocking") orelse "");

        // Prepare step 33.8: external classic scripts and module graphs
        // delay their preparation-time document until "mark as ready".
        state.delaying_the_load_event = true;

        // Step 33.11: fetch the script. Async/defer scripts and scripts of an
        // owned parser driver fetch in parallel; their networking task calls
        // onComplete. A temporary parser still fetches its blockers here.
        //
        // A request CSP blocks is a network error to Fetch: main fetch step 7
        // decides it (https://www.w3.org/TR/CSP3/ §4.1.2), from the script
        // fetch options the request carries (setUpScriptRequest), so it
        // takes the same path as any other failed fetch: result null, which
        // executing the element turns into an error event. There is no check
        // here: "prepare the script element" checks only inline scripts.

        // Step 33.11 "module": fetch an external module script graph given url,
        // and mark el ready with the result.
        if (script_type == .module) {
            if (node_document != null) {
                if (prepareExternalModuleScript(script_element, node_document.?, script_url))
                    return handleScriptSchedulingOf(allocator, script_element, parser_document, script_type, .fetching);
            } else {
                state.result = .null;
            }
            // Step 35 decides when the result counts as ready.
            return handleScriptScheduling(allocator, script_element, parser_document, script_type);
        }

        // Prepare step 23: capture the fallback encoding before fetching.
        // It is unused for inline/module scripts. No script runs between
        // step 23 and this external-classic branch.
        const encoding = classicScriptEncoding(script_element, node_document);

        // Content already cached for the element is used as-is. Otherwise the
        // embedder's loader for the parser preparing this script, when it has
        // one, stands in for "fetch a classic script" - here, at the fetch
        // step, so a script that prepare returns from earlier (a type that is
        // no JavaScript MIME type, nomodule) is never fetched.
        const cached = state.cached_source_text;
        if (cached == null) {
            // Step 35's parser-blocking case: a parser-inserted classic
            // script with neither async nor defer.
            const parser_blocking = parser_document != null and !hasAsyncAttribute(script_element) and !hasDeferAttribute(script_element);
            // The embedder's answer comes first for a parser-blocking script:
            // a result in hand, as cached source text is. Only the WPT runner
            // has an embedder loader, and this order exists only because it
            // runs testharness.js and testharnessreport.js before the page is
            // parsed - fetching them again would make a second Tests object
            // and lose the runner's completion callback. Without a loader (a
            // production embedder) or when it declines, a parser that can
            // suspend fetches asynchronously below.
            const answered: ?FetchedSource = if (parser_blocking) embedderScriptSource(loader, src) else null;
            if (answered == null) {
                // onComplete - "mark as ready" - runs from the networking
                // task that hands over the response (`ClassicScriptFetch`),
                // so script, timers and the element's moves run meanwhile:
                // for a parser-blocking script the parser waits at the
                // script end tag while the event loop spins, and resumes
                // from that task (parser_script_execution's
                // resumeAfterBlockingScript). A temporary parser (fragment,
                // XML) cannot survive a suspension, so its blocking scripts
                // are still fetched here, synchronously.
                const can_suspend = if (loader) |l| l.can_suspend else false;
                if (!parser_blocking or can_suspend) {
                    if (node_document) |doc| {
                        if (startClassicScriptFetch(script_element, doc, script_url, credentials_mode, encoding)) {
                            return handleScriptSchedulingOf(allocator, script_element, parser_document, script_type, .fetching);
                        }
                    }
                }
            }
            var fetched = answered orelse if (parser_blocking)
                networkClassicScriptSource(allocator, script_element, node_document, script_url, encoding)
            else
                fetchClassicScriptSource(allocator, loader, script_element, node_document, src, script_url, encoding);
            defer fetched.deinit();
            // Fetch-classic step 5.6 uses the response URL after redirects.
            // Keep it through the element's existing owned URL, which is also
            // what a deferred result borrows. Unredirected scripts reuse it.
            const result_url = if (fetched.final_url) |final_url|
                (if (std.mem.eql(u8, final_url, script_url)) script_url else state.setScriptUrl(final_url) catch
                    return ScriptExecutionError.OutOfMemory)
            else
                script_url;
            try setClassicScriptResult(script_element, true, fetched.body, result_url, fetched.muted, credentials_mode);
        } else {
            try setClassicScriptResult(script_element, true, null, script_url, false, credentials_mode);
        }

        // Step 35: scheduling - which also decides when the result, already
        // in hand, is delivered ("mark as ready").
        return handleScriptScheduling(allocator, script_element, parser_document, script_type);
    }

    // Step 34: Inline script (no src attribute)
    if (node_document) |doc| {
        // Step 34.1: "Let base URL be el's node document's document base URL."
        const base_url = documentBaseUrlAlloc(allocator, doc, script_element) orelse
            return ScriptExecutionError.OutOfMemory;
        defer allocator.free(base_url);

        switch (script_type) {
            .classic => {
                // Step 34.2.1: Create a classic script with base URL - the
                // document base URL now, kept by the script's [[HostDefined]]
                // record, which the document owns, so it lives as long as the
                // result. With no record, the document's URL, which the
                // document keeps too. (Its errors report the document's URL
                // as their filename: runClassicScript.)
                const script_base_url = if (classicScriptRecord(doc, base_url, script_element, credentials_mode)) |record|
                    record.script.base_url
                else
                    documentUrl(doc, script_element);
                var script = ClassicScript.init(source_text, script_base_url);
                script.credentials_mode = credentials_mode;
                script.start = start orelse .{};

                // Step 34.2.2: Mark as ready
                state.result = .{ .script = script };

                // Cache the source text for execution
                state.cacheSourceText(source_text) catch {
                    return ScriptExecutionError.OutOfMemory;
                };
            },
            .module => {
                // Prepare step 34.2 "module", step 1.
                state.delaying_the_load_event = true;
                // 34.2/module/2: block before acquiring the graph. Its fetch
                // option is true whenever potentially blocking, even if body
                // arrival prevents this document accepting another blocker.
                if (isPotentiallyRenderBlocking(script_element)) {
                    try dom.document_rendering.block(script_element);
                    state.fetch_render_blocking = true;
                }
                // Step 34.2 "module", step 3: fetch an inline module script
                // graph given source text and base URL. Its onComplete queues
                // the task that marks el ready - "even if the inline module
                // script has no dependencies or synchronously results in a
                // parse error, we won't proceed to execute the script element
                // synchronously" - which step 35's scheduling below does.
                if (prepareInlineModuleScript(script_element, doc, source_text, start orelse .{}, base_url))
                    return handleScriptSchedulingOf(allocator, script_element, parser_document, script_type, .fetching);
            },
            .importmap => return registerInlineImportMap(allocator, doc, source_text, base_url),
            .speculationrules => {
                // Parse and process speculation rules
                // Spec: https://html.spec.whatwg.org/multipage/speculative-loading.html#speculation-rules

                // Step 1: Parse the speculation rules JSON
                var speculation_result = parseSpeculationRules(allocator, source_text, base_url);
                // The parsed rule set is this step's: the document keeps
                // copies of its URLs (document_scripts.addPrefetchHint), so
                // its rules - their URLs, tags and referrer policies - go
                // here. Only the error message used to: one leaked block per
                // rule URL, at every speculationrules script (lane exitleak1:
                // order-in-prerender-activation.https.html).
                defer {
                    if (speculation_result.allocator) |alloc| {
                        if (speculation_result.error_message) |msg| {
                            alloc.free(msg);
                        }
                    }
                    speculation_result.deinit(allocator);
                }

                if (speculation_result.error_message) |err_msg| {
                    log.debug("Speculation rules parse error: {s}\n", .{err_msg});
                    return false;
                }

                // Step 2: Register speculation rules with the document
                registerSpeculationRules(doc, speculation_result) catch |err| {
                    log.debug("Failed to register speculation rules: {}\n", .{err});
                    return false;
                };

                return true;
            },
            .null => return false,
        }
    }

    // Step 35-36: Handle script scheduling based on type and attributes
    // Spec: https://html.spec.whatwg.org/multipage/scripting.html#prepare-the-script-element
    return handleScriptScheduling(allocator, script_element, parser_document, script_type);
}

/// "Prepare the script element" steps 35 and 36: where the element goes, and
/// what happens once its result is ready.
///
/// Spec: https://html.spec.whatwg.org/multipage/scripting.html#prepare-the-script-element
///
/// Delivery.fetching leaves every queue entry unready until its networking
/// task arrives. A cached result or inline module is delivered from its own
/// task; only a temporary parser's synchronously fetched blocker is ready
/// immediately. The preparation-time document owns the queue and its root.
///
/// - For step 35's first two cases, the async set and the in-order list, the
///   spec's onComplete runs from a task (fetch's processResponseConsumeBody,
///   or the networking task step 34 queues for an inline module), never inside
///   the insertion that prepared the element. So it is queued here too
///   (`queueMarkAsReady`). Marking these ready on the spot ran a
///   script-inserted `<script src>` inside `appendChild`, before the caller's
///   next statement could attach its `onload`.
/// - For the parser's cases (35.4 and 35.5) delivery sets readiness and the
///   parser executes it, resuming its driver or "the end" as appropriate.
fn handleScriptScheduling(
    allocator: std.mem.Allocator,
    script_element: *runtime.Instance,
    parser_document: ?*runtime.Instance,
    script_type: ScriptType,
) ScriptExecutionError!bool {
    return handleScriptSchedulingOf(allocator, script_element, parser_document, script_type, .in_hand);
}

/// How an element's result reaches "mark as ready".
const Delivery = enum {
    /// The result is in hand: a task delivers it, except a synchronous
    /// parser blocker whose caller is about to execute it.
    in_hand,
    /// The result is being fetched: the fetch's task delivers it
    /// (`ClassicScriptFetch`).
    fetching,
};

fn handleScriptSchedulingOf(
    allocator: std.mem.Allocator,
    script_element: *runtime.Instance,
    parser_document: ?*runtime.Instance,
    script_type: ScriptType,
    delivery: Delivery,
) ScriptExecutionError!bool {
    const has_src = hasSrcAttribute(script_element);
    const has_async = hasAsyncAttribute(script_element);
    const has_defer = hasDeferAttribute(script_element);
    const force_async = if (script_element_state.of(script_element)) |state| state.force_async else true;

    // Step 16 made the node document the preparation-time document; its lists
    // are the ones step 35 appends to.
    const node_document = getNodeDocument(script_element);

    const is_parser_inserted = parser_document != null;

    switch (script_type) {
        .classic, .module => {},
        // Import maps are registered and speculation rules parsed during
        // preparation; nothing is left to schedule.
        .importmap, .speculationrules, .null => return false,
    }

    // Step 35: a classic script with a src attribute, or any module script.
    if (script_type == .module or has_src) {
        const doc = node_document orelse return true;
        const state = script_element_state.of(script_element) orelse return false;
        // A delivery queue may synchronously drop its task on allocation
        // failure. Its cancellation already discarded this preparation;
        // do not recreate an execution owner with no remaining producer.
        if (state.preparation_time_document != doc) return false;
        try holdForExecution(script_element, state);

        if (has_async or force_async) {
            // 35.2: the set of scripts that will execute as soon as possible.
            // Tested first, and gated on "async attribute OR force async", so
            // a script the parser never touched lands here whether or not the
            // author wrote `async`.
            if (document_scripts.of(doc)) |scripts| scripts.addAsap(script_element) catch {
                dom.document_rendering.unblock(script_element);
                releaseExecutionRoot(script_element);
                return ScriptExecutionError.OutOfMemory;
            };
            if (delivery == .in_hand) queueMarkAsReady(script_element, doc);
        } else if (!is_parser_inserted) {
            // 35.3: the list of scripts that will execute in order as soon as
            // possible.
            if (document_scripts.of(doc)) |scripts| scripts.appendInOrder(script_element) catch {
                dom.document_rendering.unblock(script_element);
                releaseExecutionRoot(script_element);
                return ScriptExecutionError.OutOfMemory;
            };
            if (delivery == .in_hand) queueMarkAsReady(script_element, doc);
        } else if (has_defer or script_type == .module) {
            // 35.4: "Append el to its parser document's list of scripts that
            // will execute when the document has finished parsing"; the
            // parser runs it at "the end". (The parser document is the node
            // document but for a streaming parser's script, whose parser
            // document is the stream's own.)
            if (document_scripts.of(parser_document orelse doc)) |scripts| scripts.addWhenParsingFinished(script_element) catch {
                dom.document_rendering.unblock(script_element);
                releaseExecutionRoot(script_element);
                return ScriptExecutionError.OutOfMemory;
            };
            if (delivery == .in_hand) queueMarkAsReady(script_element, doc);
        } else {
            // 35.5: "Set el's parser document's pending parsing-blocking
            // script to el", and - its fetch being done - ready to be
            // parser-executed. The parser runs it once the script end tag's
            // steps are over: at once for a script in the document's own
            // markup, but after the enclosing script has finished for one that
            // script's document.write() inserted, which is what sets the
            // parser pause flag and stops the nested parse
            // (parser_script_execution.runPendingParsingBlockingScripts).
            if (delivery == .in_hand) {
                markReady(script_element);
                // Its result-ready steps only set parser readiness; the
                // parser executes it afterward, outside "mark as ready".
                state.delaying_the_load_event = false;
            }
            // Prepare 35.5.2: parser-blocking external classics block even
            // without an explicit blocking attribute; append is idempotent.
            dom.document_rendering.block(script_element) catch {
                dom.document_rendering.unblock(script_element);
                releaseExecutionRoot(script_element);
                return ScriptExecutionError.OutOfMemory;
            };
            setPendingParsingBlockingScript(parser_document orelse doc, script_element);
            reportDocumentWrittenBlockingScript(parser_document orelse doc);
        }
        return true;
    }

    // Step 36: an inline classic script.
    if (is_parser_inserted) {
        // 36.2: a parser-inserted script whose document has a style sheet that
        // is blocking scripts waits for it, as the pending parsing-blocking
        // script.
        // Spec: https://html.spec.whatwg.org/multipage/semantics.html#has-a-style-sheet-that-is-blocking-scripts
        if (node_document) |doc| {
            // "el's parser document has a style sheet that is blocking
            // scripts" - a streaming parser's own Document never does: the
            // live document's style sheets do not block streamed scripts.
            if (document_scripts.hasStyleSheetBlockingScripts(parser_document orelse doc)) {
                // The pending parsing-blocking script is held as 35.5's is
                // (refcount step 5i): a document's script lists are raw, and
                // each element on them is counted by its execution hold.
                // WebKit's HTMLScriptRunner keeps it as m_parserBlockingScript,
                // a RefPtr<PendingScript> holding Ref<ScriptElement>. The
                // executor takes the hold (executePendingParserBlockingScript),
                // a discard releases it (discardScheduledScript).
                if (script_element_state.of(script_element)) |state| try holdForExecution(script_element, state);
                markReady(script_element);
                setPendingParsingBlockingScript(parser_document orelse doc, script_element);
                return true;
            }
        }
    }

    // 36.3: otherwise, immediately execute the script element.
    _ = executeScriptElement(allocator, script_element) catch {};
    return true;
}

/// Prepare step 35 (and 36.2's pending parsing-blocking script): the
/// document script queue's hold on `script_element` - its execution root, a
/// wrapper root plus one counted reference (ExecutionHold) - until it
/// executes or its queue discards it. Once: a held element keeps its hold.
fn holdForExecution(script_element: *runtime.Instance, state: *script_element_state.State) ScriptExecutionError!void {
    if (state.execution_root != null or !script_element.ctx.hasEngine()) return;
    const root = engine.retainValue(script_element.ctx, .{ .instance = script_element }) catch
        return ScriptExecutionError.OutOfMemory;
    state.execution_root = script_element_state.ExecutionHold.take(script_element, root);
}

/// "Ready to be parser-executed", which Crane also reads as "the result is no
/// longer uninitialized" for the two as-soon-as-possible queues.
fn markReady(script_element: *runtime.Instance) void {
    if (script_element_state.of(script_element)) |state| state.ready_to_be_parser_executed = true;
}

/// The element's "ready to be parser-executed"; false for an object that is
/// no HTML script element.
fn isReadyToBeParserExecuted(script_element: *runtime.Instance) bool {
    const state = script_element_state.of(script_element) orelse return false;
    return state.ready_to_be_parser_executed;
}

/// Deliver the element's result from a task: "mark as ready", then run the
/// steps to run when the result is ready - here, drain the preparation-time
/// document's as-soon-as-possible queues.
///
/// Spec: https://html.spec.whatwg.org/multipage/scripting.html#mark-as-ready
/// For a fetched script the task is fetch's (the networking task source runs
/// processResponseConsumeBody); for an inline module, prepare step 34 queues
/// "an element task on the networking task source given el".
fn queueMarkAsReady(script_element: *runtime.Instance, document: *runtime.Instance) void {
    const ctx = script_element.ctx;
    if (ctx.getOptionalEventLoop() == null) return markReadyNow(ctx.allocator, script_element, document);
    const task = ctx.allocator.create(QueuedMarkAsReady) catch {
        // Allocation failure cannot turn an asynchronous completion into
        // synchronous script execution. Discard the undeliverable owner.
        discardUndeliveredScript(script_element, runtime.SlabAllocator.generationOf(script_element), document, runtime.SlabAllocator.generationOf(document));
        return;
    };
    task.* = .{
        .element = script_element,
        .generation = runtime.SlabAllocator.generationOf(script_element),
        .document = document,
        .document_generation = runtime.SlabAllocator.generationOf(document),
        .allocator = ctx.allocator,
    };
    // The element's GCReachableRef (refcount step 5d): the keep this task
    // always took, and a counted reference.
    if (dom.instance_bridge.getNodeBase(script_element)) |base| task.hold.take(script_element, base);
    // "Queue an element task on the networking task source given el" (an
    // inline module, prepare step 36), or the fetch's own task: a global task
    // given el's node document's relevant global, which is el's (lane
    // queuetask1: a removed frame's delivery is dropped, a cached page's waits).
    dom.element_tasks.queueElementTask(script_element, .networking, &runQueuedMarkAsReady, task, &dropQueuedMarkAsReady) catch dropQueuedMarkAsReady(task);
}

/// No event loop to queue on (a context built for tests): the result is still
/// owed, so deliver it now rather than lose it.
fn markReadyNow(allocator: std.mem.Allocator, script_element: *runtime.Instance, document: *runtime.Instance) void {
    const state = script_element_state.of(script_element) orelse return;
    // A document.open/abort that discarded this queue also discards delivery.
    if (state.preparation_time_document != document) return;
    const realm = script_element.ctx;
    const had_engine = realm.hasEngine();
    const generation = runtime.SlabAllocator.generationOf(script_element);
    const document_realm = document.ctx;
    const document_had_engine = document_realm.hasEngine();
    const document_generation = runtime.SlabAllocator.generationOf(document);
    markReady(script_element);
    drainReadyScripts(allocator, document);
    // "Mark as ready" steps 3-4 happen after the result-ready callback,
    // which can execute an async script and remove its frame or open its
    // document. Its fetch/graph/task owner holds the element until return.
    if ((had_engine and !realm.hasEngine()) or runtime.SlabAllocator.generationOf(script_element) != generation) return;
    if ((document_had_engine and !document_realm.hasEngine()) or runtime.SlabAllocator.generationOf(document) != document_generation) return;
    if (script_element_state.of(script_element)) |current| {
        current.steps_to_run_when_ready = null;
        current.delaying_the_load_event = false;
    }
    if (pendingParsingBlockingScript(document) == script_element) {
        if (dom.document_internals.getInputStreamManager(document)) |stream| {
            if (!stream.aborted and !stream.isExecutingScript()) stream.processInserted();
        }
    } else if (script_element_state.of(script_element)) |current| if (current.parser_document) |parser_document| {
        // A script whose parser document is not the document it was
        // prepared in - a streaming fragment parser's private Document,
        // whose parser inserted it into the live document (HTML "stream
        // HTML"; the parser's script target document): its parser waits on
        // it there. Its owner resets the back link before that Document
        // goes (html.stream_html), so a non-null one is alive.
        if (parser_document != document) resumeParserDocument(allocator, parser_document, script_element);
    };
    if ((document_had_engine and !document_realm.hasEngine()) or runtime.SlabAllocator.generationOf(document) != document_generation) return;
    // "The end" step 7 waits for the document's as-soon-as-possible
    // scripts: the drain may have emptied them - a script's end, whose
    // queued load looks at the delay again (Document's QueuedLoad).
    dom.document_lifecycle.scriptLoadDelayMayHaveEnded(document);
}

/// `script_element`, a script `parser_document`'s parser waits on, is ready
/// to be parser-executed: as the pending parsing-blocking script, its
/// parser resumes ("execute the pending parsing-blocking scripts", then "run
/// a fragment parser" - HTML "an end tag whose tag name is script", the
/// fragment case); as a deferred script of a parser that has stopped
/// parsing, the deferred scripts run on ("execute the deferred scripts").
fn resumeParserDocument(allocator: std.mem.Allocator, parser_document: *runtime.Instance, script_element: *runtime.Instance) void {
    const stream = dom.document_internals.getInputStreamManager(parser_document) orelse return;
    if (pendingParsingBlockingScript(parser_document) == script_element) {
        // Its parser's own steps: a fragment parser executes the pending
        // parsing-blocking scripts, then runs (stream_html).
        if (!stream.aborted and !stream.isExecutingScript()) stream.resumeAfterBlockingScript();
        return;
    }
    _ = allocator;
    if (!stream.eof_processed or stream.aborted) return;
    const lists = document_scripts.of(parser_document) orelse return;
    if (lists.scripts_to_execute_when_parsing_finished.items.len == 0) return;
    if (lists.scripts_to_execute_when_parsing_finished.items[0] != script_element) return;
    // Its parser, which stopped parsing, runs them on (it owns their order
    // and its own lifetime: scripted_parser's on_resumed_after_end).
    stream.processInserted();
}

/// A queued "mark as ready".
///
/// The element sits in one of its document's script queues until this runs,
/// and the spec's queue keeps it alive: a script removed from the tree before
/// its result arrives still executes (or is skipped by execute step 2) and
/// still leaves the queue. Crane's queues hold bare pointers, which the engine
/// cannot see, so the element has pending activity until the task has run
/// (`engine.keepPlatformObjectAlive`) - otherwise a collection in between
/// would leave a freed element in the queue for the next drain to execute.
/// The task's activity ends after delivery; the independent execution root
/// continues to hold an element waiting behind an unready queue head.
///
/// The document is held as (address, slab generation): nothing keeps it
/// alive while the task waits, and the slab reuses a freed Instance's
/// address.
const QueuedMarkAsReady = struct {
    element: *runtime.Instance,
    generation: u64,
    /// The preparation-time document, whose queues hold the element.
    document: *runtime.Instance,
    document_generation: u64,
    allocator: std.mem.Allocator,
    /// The element's pending activity and counted reference, from queueing
    /// to the task's end (refcount step 5d; WebKit
    /// queueTaskKeepingObjectAlive).
    hold: dom.node_holds.ReachableHold = .{},

    fn destroy(self: *QueuedMarkAsReady) void {
        // The pending activity ends with the task - unless the element went
        // anyway (its tree was freed), and its address is someone else's:
        // the hold's own check.
        self.hold.release();
        self.allocator.destroy(self);
    }
};

/// `Task.drop`: the page ended with the result undelivered.
fn dropQueuedMarkAsReady(data: ?*anyopaque) void {
    const task: *QueuedMarkAsReady = @ptrCast(@alignCast(data orelse return));
    discardUndeliveredScript(task.element, task.generation, task.document, task.document_generation);
    task.destroy();
}

fn runQueuedMarkAsReady(data: ?*anyopaque) void {
    const task: *QueuedMarkAsReady = @ptrCast(@alignCast(data orelse return));
    defer task.destroy();

    if (runtime.SlabAllocator.generationOf(task.element) != task.generation or
        runtime.SlabAllocator.generationOf(task.document) != task.document_generation)
    {
        discardUndeliveredScript(task.element, task.generation, task.document, task.document_generation);
        return;
    }

    // A task of the element's realm: executing a script and firing its load
    // or error event run in it. An error means the realm is gone.
    engine.runTaskInRealm(task.element.ctx, markAsReadySteps, task) catch {
        discardUndeliveredScript(task.element, task.generation, task.document, task.document_generation);
        return;
    };
}

fn markAsReadySteps(data: ?*anyopaque) void {
    const task: *QueuedMarkAsReady = @ptrCast(@alignCast(data.?));
    markReadyNow(task.allocator, task.element, task.document);
}

/// The parser's pending parsing-blocking script loop, one turn: if the
/// document's pending parsing-blocking script is ready to be parser-executed,
/// unset it and execute it. Returns whether one ran.
///
/// Spec: https://html.spec.whatwg.org/multipage/parsing.html#scriptEndTag
/// ("Otherwise: While the pending parsing-blocking script is not null: 1. Let
///  the script be the pending parsing-blocking script. 2. Set the pending
///  parsing-blocking script to null. ... 8. Execute the script element the
///  script.")
pub fn executePendingParserBlockingScript(
    allocator: std.mem.Allocator,
    document: *runtime.Instance,
) bool {
    const pending_script = pendingParsingBlockingScript(document) orelse return false;

    // "Spin the event loop until the parser's Document has no style sheet
    // that is blocking scripts and the script's ready to be parser-executed
    // is true."
    if (!pendingParserBlockingScriptReady(document)) return false;

    setPendingParsingBlockingScript(document, null);
    const root = takeExecutionRoot(pending_script);
    defer if (root) |held| held.release();

    _ = executeScriptElement(allocator, pending_script) catch |err| {
        log.debug("Parser-blocking script execution error: {}", .{err});
    };
    return true;
}

/// The pending parser script has its result and no stylesheet blocks it.
pub fn pendingParserBlockingScriptReady(document: *runtime.Instance) bool {
    const script = pendingParsingBlockingScript(document) orelse return false;
    return isReadyToBeParserExecuted(script) and !document_scripts.hasStyleSheetBlockingScripts(document);
}

/// The document's pending parsing-blocking script, if any.
pub fn pendingParsingBlockingScript(document: *runtime.Instance) ?*runtime.Instance {
    const scripts = document_scripts.of(document) orelse return null;
    return scripts.pending_parsing_blocking_script;
}

/// A host's blockedParser violation: a parser-blocking external script
/// written by document.write() into a top-level document (Blink's
/// MaybeDisallowFetchForDocWrittenScript -> probe::DocumentWriteFetchScript:
/// in document.write, in the outermost main frame, not deferred).
fn reportDocumentWrittenBlockingScript(document: *runtime.Instance) void {
    const lists = document_scripts.of(document) orelse return;
    if (lists.document_write_depth == 0) return;
    const window = (interfaces.Document.get_defaultView(document) catch null) orelse return;
    const bc = dom.browser_state.browsingContextOf(window) orelse return;
    if (bc.parent != null) return;
    dom.performance_monitor.reportUntimed(window.ctx, .blocked_parser, "Parser was blocked due to document.write(<script>)");
}

fn setPendingParsingBlockingScript(document: *runtime.Instance, script: ?*runtime.Instance) void {
    if (document_scripts.of(document)) |scripts| scripts.pending_parsing_blocking_script = script;
}

/// Execute all scripts that should run when document finishes parsing
/// Called when the parser reaches the end of the document
/// Spec: https://html.spec.whatwg.org/multipage/parsing.html#the-end (step 3)
pub fn executeScriptsWhenParsingFinished(
    allocator: std.mem.Allocator,
    document: *runtime.Instance,
) void {
    // Lifecycle notifications reached by a running script must not re-enter
    // the same document's drain or finish its load before the script returns.
    const scope = DrainScope.enter(document) orelse return;
    defer scope.leave();
    // Step 5.1 waits for the HEAD to be ready. Fetch completion calls the
    // document lifecycle hook to resume this loop; async scripts meanwhile
    // run only when their own networking tasks deliver their results.
    // Re-read the document and list after every execution: script can open
    // the document and discard the old queues. WebKit's
    // HTMLScriptRunner::executeScriptsWaitingForParsing uses the same head
    // readiness check and takes each pending script before running it.
    while (true) {
        const lists = document_scripts.of(document) orelse return;
        if (lists.scripts_to_execute_when_parsing_finished.items.len == 0) return;
        const script = lists.scripts_to_execute_when_parsing_finished.items[0];
        if (!isReadyToBeParserExecuted(script) or document_scripts.hasStyleSheetBlockingScripts(document)) return;
        _ = lists.scripts_to_execute_when_parsing_finished.orderedRemove(0);
        const root = takeExecutionRoot(script);
        defer if (root) |held| held.release();
        _ = executeScriptElement(allocator, script) catch |err| {
            log.debug("Deferred script execution error: {}\n", .{err});
        };
    }
}

/// Whether "the end" must still wait at step 5 before DOMContentLoaded.
pub fn parsingFinishedScriptsPending(document: *runtime.Instance) bool {
    if (isDraining(document)) return true;
    const lists = document_scripts.of(document) orelse return false;
    return lists.scripts_to_execute_when_parsing_finished.items.len != 0;
}

fn takeExecutionRoot(script: *runtime.Instance) ?script_element_state.ExecutionHold {
    const state = script_element_state.of(script) orelse return null;
    return state.takeExecutionRoot();
}

fn releaseExecutionRoot(script: *runtime.Instance) void {
    if (takeExecutionRoot(script)) |root| root.release();
}

/// Discard a document's prepared scripts without executing them. The parser
/// owner calls this when destruction ends all of its old queues.
/// Each queue owns an independent root even after a fetch's task has ended.
pub fn discardDocumentScripts(document: *runtime.Instance) void {
    const lists = document_scripts.of(document) orelse return;
    if (lists.pending_parsing_blocking_script) |script| {
        lists.pending_parsing_blocking_script = null;
        discardScheduledScript(script);
    }
    while (lists.scripts_to_execute_asap.pop()) |script| discardScheduledScript(script);
    while (lists.scripts_to_execute_in_order_asap.pop()) |script| discardScheduledScript(script);
    while (lists.scripts_to_execute_when_parsing_finished.pop()) |script| discardScheduledScript(script);
}

/// A parser being replaced relinquishes its blocker and deferred scripts;
/// ordinary document.open preserves scripts in the document's ASAP queues.
/// WebKit Document::implicitOpen detaches its parser, whose HTMLScriptRunner
/// owns the parsing-blocking and execute-after-parsing queues, while the
/// document's separate ScriptRunner continues to own its dynamic/async work.
pub fn discardParserScripts(document: *runtime.Instance) void {
    const lists = document_scripts.of(document) orelse return;
    if (lists.pending_parsing_blocking_script) |script| {
        lists.pending_parsing_blocking_script = null;
        discardScheduledScript(script);
    }
    while (lists.scripts_to_execute_when_parsing_finished.pop()) |script| discardScheduledScript(script);
}

/// A delivery that cannot run relinquishes only its own preparation. Remove
/// the borrowed queue entry before releasing its independent execution root.
/// This also handles queueTask calling drop synchronously on allocation
/// failure, before preparation has reached its scheduling step.
fn discardUndeliveredScript(script: *runtime.Instance, generation: u64, document: *runtime.Instance, document_generation: u64) void {
    if (runtime.SlabAllocator.generationOf(script) != generation) return;
    const state = script_element_state.of(script) orelse return;
    if (state.preparation_time_document != document or
        state.preparation_time_document_generation != document_generation) return;
    var removed_parser_blocker = false;
    if (runtime.SlabAllocator.generationOf(document) == document_generation) {
        if (document_scripts.of(document)) |lists| {
            if (lists.pending_parsing_blocking_script == script) {
                lists.pending_parsing_blocking_script = null;
                removed_parser_blocker = true;
            }
            removeScheduledEntry(&lists.scripts_to_execute_asap, script);
            removeScheduledEntry(&lists.scripts_to_execute_in_order_asap, script);
            removeScheduledEntry(&lists.scripts_to_execute_when_parsing_finished, script);
        }
    }
    discardScheduledScript(script);
    if (runtime.SlabAllocator.generationOf(document) == document_generation)
        dom.document_lifecycle.scriptDeliveryDiscarded(document, removed_parser_blocker);
}

fn removeScheduledEntry(list: *std.ArrayList(*runtime.Instance), script: *runtime.Instance) void {
    for (list.items, 0..) |entry, index| {
        if (entry == script) {
            _ = list.orderedRemove(index);
            return;
        }
    }
}

fn discardScheduledScript(script: *runtime.Instance) void {
    const state = script_element_state.of(script) orelse return;
    const preparation_document = state.preparation_time_document;
    const preparation_generation = state.preparation_time_document_generation;
    // Relinquish the borrowed membership before canceling owners/roots.
    if (preparation_document) |document| {
        if (runtime.SlabAllocator.generationOf(document) == state.preparation_time_document_generation) {
            dom.document_rendering.remove(document, script);
        }
    }
    dom.document_rendering.unblock(script);
    // Delivery tasks may still be queued. They see that the old preparation
    // was discarded, and release their own owner without running script.
    state.preparation_time_document = null;
    state.preparation_time_document_generation = 0;
    state.ready_to_be_parser_executed = false;
    state.delaying_the_load_event = false;
    state.steps_to_run_when_ready = null;
    state.discard_on_abort = false;
    if (preparation_document) |document| {
        if (runtime.SlabAllocator.generationOf(document) == preparation_generation) {
            if (document_modules.getLoader(document)) |opaque_loader| {
                const loader: *module_script.AsyncModuleLoader = @ptrCast(@alignCast(opaque_loader));
                loader.cancelElement(script);
            }
        }
    }
    // Its parser is no longer watching for this response. Drop transport
    // work too; a task already queued retains its owner until callback/drop.
    var index: usize = 0;
    while (index < fetchesIn(script.ctx).len) {
        const owner = fetchesIn(script.ctx)[index];
        if (owner.element != script or !owner.elementIsLive()) {
            index += 1;
            continue;
        }
        owner.cancel_requested = true;
        cancelFetch(owner);
    }
    releaseExecutionRoot(script);
}

/// Register the HTML script fetch owner's abort and destruction steps once.
/// Called by HTMLScriptElement.installHooks, through its own interface.
pub fn installFetchHooks() void {
    dom.document_fetches.install(.{
        .discard = &discardRealmFetches,
        .prepare_abort = &prepareAbortFetches,
        .abort = &abortPreparedFetches,
    });
    dom.document_fetches.install(.{
        .discard = &discardRealmModuleFetches,
        .prepare_abort = &prepareAbortModuleFetches,
        .abort = &abortPreparedModuleFetches,
    });
}

/// A drain of a document's ready-script queues, entered on the agent that
/// runs it (`AgentHost.script_drain`, html_core agent_host.ScriptDrain).
///
/// A script that runs from a drain can insert another script, which re-enters
/// `handleScriptScheduling` and asks for a drain of its own. Letting that
/// recurse would nest arbitrarily deep on a page that appends a script per
/// script, and would run the inner script BEFORE the outer loop had finished
/// its own list. So the agent records the document its innermost drain walks,
/// and a drain of that document does not start.
///
/// It records the DOCUMENT rather than a bare boolean, because a script in one
/// document can insert a script into another - an iframe's, or one from
/// `createHTMLDocument` - and a flag would suppress that document's drain
/// while nobody was walking its queues, stranding the script forever. The
/// outer loop only ever rescans the document it was given. The depth is the
/// backstop for a mutually-recursive pair of documents inserting into each
/// other, which the per-document guard alone does not stop.
///
/// Both are the AGENT's, never the process's: the nesting is on the agent's
/// own stack. As process-wide variables, two Browsers' drains on two threads
/// interleaved on them - the drain that ended second put back the document the
/// other Browser's drain had been walking, so that document's every later
/// drain returned at once and its scripts never ran, and two unguarded
/// decrements at once underflowed the depth
/// (tests/html/instances_script_drain_test.zig).
const DrainScope = struct {
    /// The agent's drain state; null for an agent with no host - an
    /// engine-less test's, which runs no script and so cannot re-enter.
    state: ?*ScriptDrain,
    /// What `enter` found, which `leave` puts back.
    previous: ?*const anyopaque,

    /// Enter a drain of `document` on its agent - null when it must not
    /// start: the agent's innermost drain is already walking `document`, or
    /// drains are nested `max_drain_depth` deep.
    ///
    /// The state is found HERE, once, and `leave` uses the pointer: the
    /// scripts the drain runs can end the document's realm (a frame's script
    /// removing its frame), but not its agent, which ends with its Browser.
    fn enter(document: *runtime.Instance) ?DrainScope {
        const state = drainStateOf(document) orelse return .{ .state = null, .previous = null };
        if (state.document == @as(*const anyopaque, document)) return null;
        if (state.depth >= max_drain_depth) return null;
        const scope: DrainScope = .{ .state = state, .previous = state.document };
        state.document = document;
        state.depth += 1;
        return scope;
    }

    fn leave(self: DrainScope) void {
        const state = self.state orelse return;
        state.document = self.previous;
        state.depth -= 1;
    }
};

const ScriptDrain = @import("html_core").agent_host.ScriptDrain;
const max_drain_depth = 16;

/// The drain state of the agent `document`'s realm belongs to (a document's
/// realm is a window realm: its agent is its Browser's window agent).
fn drainStateOf(document: *runtime.Instance) ?*ScriptDrain {
    const host: *@import("html_core").agent_host.AgentHost = @import("dom").agent_hosts.ofOwnAgent(document.ctx) orelse return null;
    return &host.script_drain;
}

/// Whether the innermost drain on `document`'s agent is walking `document`.
fn isDraining(document: *runtime.Instance) bool {
    const state = drainStateOf(document) orelse return false;
    return state.document == @as(*const anyopaque, document);
}

/// Run the document's ready scripts from both "as soon as possible" queues.
///
/// Spec: the steps to run when the result is ready of "prepare the script
/// element" step 35.2 - execute el, then remove it from the set - and 35.3 -
/// while the list's first script is ready, execute it and remove it. It runs
/// from `runQueuedMarkAsReady`, the task that delivers a result.
///
/// Nothing drained these queues at all before this existed, so every async or
/// force-async script - which is every `<script src>` that script inserted -
/// was queued and then simply forgotten.
fn drainReadyScripts(allocator: std.mem.Allocator, document: *runtime.Instance) void {
    const scope = DrainScope.enter(document) orelse return;
    defer scope.leave();

    // Bounded so a script that reinserts itself cannot spin forever.
    var guard: usize = 0;
    while (guard < 1024) : (guard += 1) {
        if (runOneReadyAsapScript(allocator, document)) continue;
        if (runOneReadyInOrderScript(allocator, document)) continue;
        break;
    }
}

/// Run one ready script from the "execute as soon as possible" SET, if any.
///
/// The list is re-read on every call rather than iterated once. It is the
/// ArrayList's `items` slice, and executing a script can append to that list
/// and reallocate it - walking the original slice would be a use-after-free
/// on the hottest DOM path there is.
fn runOneReadyAsapScript(allocator: std.mem.Allocator, document: *runtime.Instance) bool {
    const lists = document_scripts.of(document) orelse return false;
    for (lists.scripts_to_execute_asap.items) |script| {
        if (!isReadyToBeParserExecuted(script)) continue;
        // A script still being fetched has no result to deliver yet.
        if (isFetching(script)) continue;
        // Its own result-delivery task has run.
        markReady(script);
        lists.removeAsap(script);
        const root = takeExecutionRoot(script);
        defer if (root) |held| held.release();
        _ = executeScriptElement(allocator, script) catch |err| {
            log.debug("ASAP script execution error: {}", .{err});
        };
        return true;
    }
    return false;
}

/// Run the head of the "execute in order as soon as possible" LIST, if ready.
///
/// Order is the whole point of this list, so a script that is not ready blocks
/// the ones behind it rather than being skipped.
fn runOneReadyInOrderScript(allocator: std.mem.Allocator, document: *runtime.Instance) bool {
    const lists = document_scripts.of(document) orelse return false;
    const script = lists.firstInOrder() orelse return false;

    // An unready head stays where it is, ahead of the rest. (Appending it
    // after them let the script behind it run first as soon as fetches
    // stopped all ending at once.)
    if (!isReadyToBeParserExecuted(script)) return false;

    // Off the list before it runs, as "remove the first element" precedes
    // executing it.
    _ = lists.removeFirstInOrder();
    const root = takeExecutionRoot(script);
    defer if (root) |held| held.release();
    _ = executeScriptElement(allocator, script) catch |err| {
        log.debug("In-order async script execution error: {}", .{err});
    };
    return true;
}

/// Execute every ready script in the document's "execute ASAP" set.
pub fn executeScriptsAsap(allocator: std.mem.Allocator, document: *runtime.Instance) void {
    drainReadyScripts(allocator, document);
}

/// Execute the head of the document's "execute in order ASAP" list while ready.
pub fn executeScriptsInOrderAsap(allocator: std.mem.Allocator, document: *runtime.Instance) void {
    drainReadyScripts(allocator, document);
}

/// Execute the script element
/// Spec: https://html.spec.whatwg.org/multipage/scripting.html#execute-the-script-element
///
/// Executes the prepared script using V8.
pub fn executeScriptElement(
    allocator: std.mem.Allocator,
    script_element: *runtime.Instance,
) ScriptExecutionError!void {
    // Step 1: Let document be el's node document
    const node_document = getNodeDocument(script_element) orelse {
        return ScriptExecutionError.InvalidScriptElement;
    };

    // Only an HTML script element has a result to execute: with no state,
    // its preparation-time document is null, which step 2 below returns on.
    const state = script_element_state.of(script_element) orelse return;

    // Step 2: If el's preparation-time document is not equal to document, return
    const prep_time_doc = state.preparation_time_document;
    if (prep_time_doc != node_document) {
        return;
    }

    // Step 3: unblock before either error dispatch or script evaluation.
    dom.document_rendering.unblock(script_element);

    // Step 4: If el's result is null, fire error event and return
    const result = state.result;
    switch (result) {
        .null => {
            // Fire error event per spec
            fireErrorEvent(allocator, script_element);
            return;
        },
        .uninitialized => {
            return ScriptExecutionError.InvalidScriptElement;
        },
        else => {},
    }

    // Step 5: If el's from an external file is true or type is "module",
    // increment ignore-destructive-writes counter
    const from_external = state.from_external_file;
    const script_type = state.script_type;
    const should_increment_counter = from_external or script_type == .module;

    if (should_increment_counter) {
        if (document_scripts.of(node_document)) |lists| lists.incrementIgnoreDestructiveWrites();
    }
    // Asked again after the script: it may have freed the document.
    defer if (should_increment_counter) {
        if (document_scripts.of(node_document)) |lists| lists.decrementIgnoreDestructiveWrites();
    };

    // Step 6: Execute based on script type
    switch (script_type) {
        .classic => {
            // Step 6.1: Let oldCurrentScript be document's currentScript
            // Step 6.2: a shadow-tree script exposes null; otherwise el.
            // Choose at execution entry, so moving a running script does
            // not change the value (WebKit/Gecko's current-script scopes).
            const old_current_script = swapCurrentScript(node_document, currentScriptAtEntry(script_element));

            // Step 6.3: Run the classic script given by el's result.
            runClassicScript(script_element, node_document, from_external);

            // Step 6.4: Set currentScript back to oldCurrentScript
            _ = swapCurrentScript(node_document, old_current_script);
        },
        .module => {
            // Step 6 "module": document's currentScript is null while a module
            // runs (it is never set on this path); run the module script given
            // by el's result.
            runModuleScript(script_element, node_document);
        },
        .importmap => {
            // Step 6.3: Register an import map
            // Not yet implemented
        },
        .speculationrules => {
            // Step 6.4: Register speculation rules
            // Not yet implemented
        },
        .null => {},
    }

    // Step 7: Decrement counter was handled with defer above.
    //
    // No microtask checkpoint here: "run a classic script" and "run a module
    // script" end with "clean up after running script", which performs it
    // when the JavaScript execution context stack is empty - and must not
    // when this script was executed from inside another (appendChild from a
    // script), which a checkpoint here did regardless.

    // Step 8: If el's from an external file is true, fire load event
    if (from_external) {
        fireLoadEvent(allocator, script_element);
    }
}

/// Run a classic script: el's result, in the realm of el's node document.
/// Spec: https://html.spec.whatwg.org/multipage/webappapis.html#run-a-classic-script
///
/// "Prepare the script element" creates the script with "el's node document's
/// relevant settings object" (step 33.2 / 34.2), and "execute the script
/// element" step 2 returns unless that document is still the preparation-time
/// document - so the script runs in `document`'s realm, which differs from
/// el's own realm when el was created in another document and inserted here
/// (Chrome 157, Firefox 160 and Safari 27.2 pass
/// WebCryptoAPI/algorithm-discards-context.https.window.js 13/13, whose child
/// scripts are created in the top-level document). Module scripts do the same
/// (`moduleEnvironment`).
fn runClassicScript(script_element: *runtime.Instance, document: *runtime.Instance, from_external: bool) void {
    const state = script_element_state.of(script_element) orelse return;
    const script = switch (state.result) {
        .script => |s| s,
        else => return,
    };

    // CRITICAL: Always use getCachedSourceText for the source.
    // The source_text in ClassicScript is a dangling pointer to memory freed
    // at the end of prepareScriptElement. The cached source text is a
    // properly duplicated copy stored in the element's script element state.
    const source = state.cached_source_text orelse return;

    // The resource name errors and stack traces report: the URL an external
    // script was requested from - never a redirect's, which would leak where
    // a cross-origin redirect led (State.request_url; its base URL stays the
    // response's) - and the document's URL for an inline one.
    const url = if (from_external) (state.request_url orelse script.base_url) else documentUrl(document, script_element);
    // An inline script's text is embedded in its document: what it reports,
    // it reports at its document lines. An external one is its own resource.
    const text: engine.ScriptSource = if (from_external) .{ .utf8 = source } else .{ .embedded = .{ .utf8 = source, .start = script.start } };
    runClassicScriptSource(script_element, document, text, url, script.base_url, if (from_external) url else null, script.muted_errors, script.credentials_mode);
}

/// `runClassicScriptSource` for text that is a resource of its own.
fn runClassicScriptText(element: *runtime.Instance, document: *runtime.Instance, source: []const u8, url: []const u8, base_url: []const u8, original_source_url: ?[]const u8, muted: bool, credentials_mode: fetch.internal.CredentialsMode) void {
    runClassicScriptSource(element, document, .{ .utf8 = source }, url, base_url, original_source_url, muted, credentials_mode);
}

/// "Create a classic script" from `source` with `base_url`, and "run a classic
/// script" with rethrow errors false, in the realm of `document`, the node
/// document of `element` (an HTML or SVG script) - its settings object's: the
/// engine's operation, which prepares to run script, reports a
/// parse error or a thrown exception through `reportClassicScriptError`, and
/// cleans up after running script - the microtask checkpoint, when the
/// JavaScript execution context stack is then empty. `url` is the script's
/// resource name, the filename of what it throws. `original_source_url` is
/// Long Animation Frames' "original source URL" of the script: the URL an
/// external script was requested from, before any redirect; null for an
/// inline one.
///
/// Spec: https://html.spec.whatwg.org/multipage/webappapis.html#run-a-classic-script
fn runClassicScriptSource(element: *runtime.Instance, document: *runtime.Instance, source: engine.ScriptSource, url: []const u8, base_url: []const u8, original_source_url: ?[]const u8, muted: bool, credentials_mode: fetch.internal.CredentialsMode) void {
    // Create-a-classic-script's settings object: the node document's
    // relevant settings object, whose realm is the document's own.
    const realm = document.ctx;
    // Create-classic step 1 sanitizes a muted script's import base, while
    // its resource name remains the response URL for error reporting.
    // HTML PR 5753 (2020-07-24), WPT 23560: Chrome 155 ships it; Firefox 158
    // (bug 1646034) and Safari 27 (WebKit 214754) lag, with implementer
    // consensus and no objection. Chromium: crbug 1082086. Follow the newer spec.
    // https://github.com/whatwg/html/pull/5753
    const import_base_url = if (muted) "about:blank" else base_url;
    const host_defined: ?*anyopaque = if (classicScriptRecord(document, import_base_url, element, credentials_mode)) |record| &record.script else null;
    var host = ClassicScriptReport{ .realm = realm, .muted = muted };
    // "Create a classic script" step 9: Long Animation Frames "record classic
    // script creation time" given the script and its original source URL -
    // its exposed source URL is that, or its base URL for an inline script.
    // The engine's operation is the script's creation (ParseScript) and its
    // run, so creation is recorded right before it, and "run a classic
    // script" step 3 - record classic script execution start time - between
    // the two (ClassicScriptOptions.evaluation_starting).
    const created = dom.script_timing.recordClassicScriptCreationTime(realm, original_source_url orelse base_url, muted);
    defer dom.script_timing.leave(created);
    var execution_start = ClassicExecutionStart{ .created = created, .muted = muted };
    engine.runClassicScriptWithOptions(realm, source, url, .{ .host_defined = host_defined, .muted_errors = muted, .evaluation_starting = .{ .steps = ClassicExecutionStart.steps, .data = &execution_start } }, .{
        .report = reportClassicScriptError,
        .host = &host,
    }) catch |err| switch (err) {
        // Step 8.3: thrown, and reported.
        error.ExceptionReported => {},
        else => log.debug("classic script not run: {}", .{err}),
    };
}

/// "Run a classic script" step 3, the engine's evaluation_starting: Long
/// Animation Frames "record classic script execution start time".
const ClassicExecutionStart = struct {
    created: ?dom.script_timing.Entered,
    muted: bool,

    fn steps(data: ?*anyopaque) void {
        const self: *const ClassicExecutionStart = @ptrCast(@alignCast(data orelse return));
        dom.script_timing.recordClassicScriptExecutionStartTime(self.created, self.muted);
    }
};

/// Who "run a classic script" step 8.3 reports to, and how: the global of the
/// realm the script ran in - its settings object's - with the script's muted
/// errors flag.
const ClassicScriptReport = struct {
    realm: runtime.Context,
    muted: bool,
};

/// `engine.Reporter.report` for classic scripts: "report an exception" for the
/// script's global, with its muted errors flag. Step 2's error information is
/// the engine's, extracted where the script threw.
fn reportClassicScriptError(host: ?*anyopaque, info: *const engine.ErrorInfo) void {
    const report: *const ClassicScriptReport = @ptrCast(@alignCast(host orelse return));
    const window = windowOfRealm(report.realm) orelse return;
    const extracted: runtime.ErrorInfo = .{
        .message = info.message,
        .filename = info.filename,
        .lineno = info.lineno,
        .colno = info.colno,
        .error_value = if (info.error_value == .undefined) null else info.error_value,
    };
    _ = report_exception.reportErrorInfo(window, &extracted, .{ .muted = report.muted });
}

// =============================================================================
// Classic scripts' [[HostDefined]]
// =============================================================================

/// A classic script's [[HostDefined]] in a Window realm (engine protocol
/// R31): the `module_script.ClassicScript` an import() in the script names as
/// its referrer (`ImportReferrer.script`), whose base URL the specifier
/// resolves against (HostLoadImportedModule step 6).
///
/// HTML's classic script lives for as long as anything can still run it - a
/// function it defined can call import() at any time - which the spec leaves
/// to garbage collection. Crane keeps one record per base URL and fetch
/// options in the document's module map, under "classic:..." (the prefix
/// tells `disposeModuleMapEntry` what it is), so it has the owner and the
/// lifetime of the module scripts beside it (an inline module script is in no
/// spec map either): the document frees it. The engine keeps only the
/// record's address, so `liveClassicScript` checks it against the records of
/// the calling realm's agent before reading it; an import() from a function
/// that outlived its document resolves against the realm's document base URL
/// instead. (A freed record's address reused by a new one reads as the new
/// one - a wrong base URL, never freed memory - as `module_script.scriptOf`
/// accepts for module scripts.)
///
/// The records alive are the AGENT's (`AgentHost.classic_scripts`): only the
/// agent's realms run its scripts' functions, on its thread. As one
/// process-wide list, linked and unlinked from two Browsers' threads at once,
/// they lost each other's records (tests/html/instances_classic_scripts_test.zig).
const ClassicScriptRecord = struct {
    /// First, so the engine's pointer to it is the record's.
    script: module_script.ClassicScript,
    /// Its place in its agent's `ClassicScripts`.
    live: ClassicScripts.Link = .{},
    allocator: std.mem.Allocator,

    fn destroy(self: *ClassicScriptRecord) void {
        const alloc = self.allocator;
        ClassicScripts.remove(&self.live);
        alloc.free(self.script.base_url);
        if (self.script.nonce.len > 0) alloc.free(self.script.nonce);
        alloc.destroy(self);
    }
};

const ClassicScripts = @import("html_core").agent_host.ClassicScripts;

/// The classic script records of `realm`'s agent; null for an agent with no
/// host - an engine-less test's, or an adapter's that keeps none.
fn classicScriptsOf(realm: runtime.Context) ?*ClassicScripts {
    const host: *@import("html_core").agent_host.AgentHost = @import("dom").agent_hosts.ofOwnAgent(realm) orelse return null;
    return &host.classic_scripts;
}

const classic_script_key_prefix = "classic:";

/// `document`'s classic script record for `base_url` and the fetch options
/// an import() from the script reads, made with its own copies if absent.
/// Scripts that agree on the URL and every retained option share one. Null when it cannot be made, or when the
/// document's agent keeps no records to find it among - the script then runs
/// with no [[HostDefined]], and an import() in it resolves against the
/// document's base URL with the default options.
fn classicScriptRecord(document: *runtime.Instance, base_url: []const u8, element: *runtime.Instance, credentials_mode: fetch.internal.CredentialsMode) ?*ClassicScriptRecord {
    const records = classicScriptsOf(document.ctx) orelse return null;
    const allocator = runtime.allocatorOf(document);
    const options = scriptFetchOptions(element, credentials_mode);
    const map = documentModuleMap(document);
    // Include every retained option: otherwise equal-URL classics can share
    // another script's import credentials. HTML PR 3044 specifies inheritance;
    // WPT 49d0a2ef3a and crbugs 1133238/1114988 cover Chromium's implementation.
    // Chrome 155 passes; Firefox 158 and Safari 27 lag, with no Gecko/WebKit
    // bug or negative position found. Per the newer-spec ruling, follow HTML.
    // https://github.com/whatwg/html/pull/3044
    const key = std.mem.concat(allocator, u8, &.{ classic_script_key_prefix, options.nonce, "\x00", @tagName(options.referrer_policy), "\x00", if (options.render_blocking) "1" else "0", "\x00", @tagName(options.credentials_mode), "\x00", base_url }) catch return null;
    defer allocator.free(key);
    if (map.getFn(map.context, key)) |value| return @ptrCast(@alignCast(value));

    const record = allocator.create(ClassicScriptRecord) catch return null;
    const owned_base_url = allocator.dupe(u8, base_url) catch {
        allocator.destroy(record);
        return null;
    };
    const owned_nonce: []const u8 = if (options.nonce.len > 0) (allocator.dupe(u8, options.nonce) catch {
        allocator.free(owned_base_url);
        allocator.destroy(record);
        return null;
    }) else "";
    record.* = .{ .script = .{ .base_url = owned_base_url, .nonce = owned_nonce, .referrer_policy = options.referrer_policy, .credentials_mode = options.credentials_mode, .render_blocking = options.render_blocking }, .allocator = allocator };
    records.add(&record.live);
    if (!map.putFn(map.context, key, record)) {
        record.destroy();
        return null;
    }
    return record;
}

/// The classic script record whose script `host_defined` is - an import()'s
/// referrer in `realm` - while it exists. Only `realm`'s agent's records are
/// searched: no other agent's script runs in it.
fn liveClassicScript(realm: runtime.Context, host_defined: *anyopaque) ?*ClassicScriptRecord {
    const records = classicScriptsOf(realm) orelse return null;
    var it = records.first();
    while (it) |link| : (it = link.next()) {
        const record: *ClassicScriptRecord = @fieldParentPtr("live", link);
        if (@as(*anyopaque, @ptrCast(&record.script)) == host_defined) return record;
    }
    return null;
}

/// The document's module map dispose function: its classic script records,
/// which their "classic:" keys name, and its module scripts.
fn disposeModuleMapEntry(key: []const u8, value: *anyopaque) void {
    if (std.mem.startsWith(u8, key, classic_script_key_prefix)) {
        const record: *ClassicScriptRecord = @ptrCast(@alignCast(value));
        return record.destroy();
    }
    module_script.disposeEntry(value);
}

/// Step 34.2's "importmap" case, for an HTML or an SVG script whose type is
/// "importmap": parse `source_text` relative to `base_url` and register the
/// import map with `document`'s. True when it was registered.
/// Spec: https://html.spec.whatwg.org/multipage/webappapis.html#import-map-parse-result
fn registerInlineImportMap(allocator: std.mem.Allocator, doc: *runtime.Instance, source_text: []const u8, base_url: []const u8) bool {
    // Step 1: Check if import map has already been acquired
    if (document_modules.importMapAcquired(doc)) {
        // Only one import map per document is allowed
        // Subsequent import maps are ignored with a console warning
        log.debug("Import map ignored: document already has an import map\n", .{});
        return false;
    }

    // Step 2: Parse the import map JSON
    var import_map_result = parseImportMap(allocator, source_text, base_url);
    // The parse result is this step's: registering it copies
    // every specifier, scope and URL into the document's map
    // (Document's add(Scoped)ImportMapping dupe each one). Left,
    // its maps, keys and resolved URLs leaked per import map.
    defer import_map_result.deinit(allocator);
    defer {
        if (import_map_result.allocator) |alloc| {
            if (import_map_result.error_message) |msg| {
                alloc.free(msg);
            }
        }
    }

    if (import_map_result.error_message) |err_msg| {
        log.debug("Import map parse error: {s}\n", .{err_msg});
        return false;
    }

    // Step 3: Register the import map
    registerImportMap(doc, import_map_result) catch |err| {
        log.debug("Failed to register import map: {}\n", .{err});
        return false;
    };

    // Step 4: Mark import map as acquired
    document_modules.acquireImportMap(doc);

    return true;
}

// =============================================================================
// SVG script elements
// =============================================================================

const xlink_namespace = "http://www.w3.org/1999/xlink";
const script_elements = @import("dom").script_elements;

/// `element`'s script element state - parser-inserted, already started - if
/// it is an SVG script element (SVGScriptElement keeps it; the hook reaches
/// it).
fn svgScriptState(element: *runtime.Instance) ?*script_elements.ScriptFlags {
    return script_elements.svgFlags(element);
}

/// Whether `element` is an SVG script element.
pub fn isSvgScriptElement(element: *runtime.Instance) bool {
    return svgScriptState(element) != null;
}

/// An SVG script became connected, or its children changed while connected:
/// HTML's post-connection and children-changed steps, which prepare a script
/// that is not parser-inserted.
pub fn svgScriptInsertionOrChildrenChanged(allocator: std.mem.Allocator, element: *runtime.Instance) void {
    const state = svgScriptState(element) orelse return;
    if (state.parser_inserted or state.already_started) return;
    if (!isConnected(element)) return;
    prepareSvgScriptElement(allocator, element, false, null);
}

/// "Process the SVG script element according to the SVG rules" - the parser's
/// end-tag step for an SVG script.
///
/// Spec: https://html.spec.whatwg.org/multipage/parsing.html#parsing-main-inforeign
/// ("An end tag whose tag name is "script", if the current node is an SVG
/// script element")
pub fn processSvgScriptElement(allocator: std.mem.Allocator, element: *runtime.Instance) void {
    processSvgScriptElementWithLoader(allocator, element, null);
}

/// XML's parser uses the same embedder fetch hook for SVG and XHTML
/// scripts. Only this element may use it: scripts inserted while it runs
/// retain the ordinary network path, as prepareScriptElementWithLoader does.
pub fn processSvgScriptElementWithLoader(
    allocator: std.mem.Allocator,
    element: *runtime.Instance,
    loader: ?ParserScriptLoader,
) void {
    prepareSvgScriptElement(allocator, element, true, loader);
}

/// "Prepare the script element" for an SVG script.
///
/// SVG 2 §15.2: "A script element is equivalent to the script element in
/// HTML", so this is HTML's algorithm with SVG's differences - Blink runs its
/// SVGScriptElement through the same ScriptLoader as HTMLScriptElement. Its URL
/// is its `href`, or the deprecated `xlink:href`, never `src`; and it has no
/// async or defer. So an external script the parser meets is fetched and run
/// at its end tag, as a parser-blocking HTML script is; one inserted by script
/// is fetched at insertion and run from a task, as a force-async HTML script
/// is.
///
/// Deviation, stated: type="module" is not supported for SVG. An inline
/// type="importmap" is (step 34.2), as in Chrome 157, Firefox 160 and Safari
/// 27.2 (trusted-types/script-enforcement-007.html and -009.https.html's
/// SVGScriptElement importmap cases).
fn prepareSvgScriptElement(allocator: std.mem.Allocator, element: *runtime.Instance, from_parser_end_tag: bool, loader: ?ParserScriptLoader) void {
    const state = svgScriptState(element) orelse return;
    // Step 1.
    if (state.already_started) return;
    // SVG 2 5.5.1: "Within a use-element shadow tree, script elements are
    // inert (do not execute)": an instanced script - or one script put in a
    // use tree - is never prepared, its "already started" left as cloned.
    // Gecko returns here (ScriptElement::MaybeProcessScript:
    // IsInSVGUseShadowTree; firefox 8f4b9076fe39), which covers a clone that
    // never started - a type made JavaScript after it became connected, a
    // script another document's parser made - as svg/struct/scripted/
    // use-script-not-executed.html pins (all three pass; Blink and WebKit
    // instance no script). Ruling useclone1-1.
    if (dom.svg_use_shadow.isInUseTree(element)) return;
    // Steps 2-3: the parser document is let go of; step 14 restores it.
    const parser_inserted = state.parser_inserted or from_parser_end_tag;
    state.parser_inserted = false;

    // The href's value is HELD - a count on its record (dom.element_data.Hold)
    // - for this whole algorithm: step 5 can run script (a Trusted Types
    // default policy), which can change or remove the attribute, and the
    // steps after it still read the value read here (lane nd2 batch 2's
    // audit: a borrowed value across that point read freed bytes).
    const href_hold: ?dom.element_data.Hold = if (dom.element_data.of(element)) |attributes|
        attributes.holdAttribute(null, "href") orelse attributes.holdAttribute(xlink_namespace, "href")
    else
        null;
    defer if (href_hold) |held| held.end();
    const href: ?[]const u8 = if (href_hold) |held| held.value() else null;

    // Step 5 (Trusted Types 4.1.2.7, as the spec asks of SVG scripts too):
    // prepare the script text; the source is the script text. Step 6: no
    // href and no source - return before "already started", so text added
    // later runs it.
    const source = (prepareTheScriptText(allocator, element, "SVGScriptElement text") catch return) orelse return;
    defer allocator.free(source);
    if (href == null and source.len == 0) return;

    // Step 7.
    if (!isConnected(element)) return;

    // Steps 8-13: the type. A JavaScript MIME type, or none, is classic.
    const script_type = determineScriptType(element);
    if (script_type != .classic and script_type != .importmap) return;

    // Step 14.
    if (parser_inserted) state.parser_inserted = true;
    // Step 15.
    state.already_started = true;

    // Step 18.
    const document = getNodeDocument(element) orelse return;
    if (!scriptingEnabled(document)) return;

    // Step 21: "If el does not have a src content attribute" - an SVG
    // script's is href - "and the Should element's inline behavior be blocked
    // by Content Security Policy? algorithm returns "Blocked" when given el,
    // "script", and source text, then return." As HTML's (prepareScript);
    // an SVG document a navigation loads with a script-src policy runs none
    // of its inline scripts (content-security-policy/svg/svg-policy-with-
    // resource.html).
    // A violation reports the script's start in its document when no
    // script is running - the parser blocking it - as an HTML script's does
    // (nonce-enforce-blocked.html's SVG case expects its line).
    if (href == null) {
        const nonce = getNonceAttribute(element);
        const start: ?script_elements.StartPosition = if (parser_inserted) state.start else null;
        if (dom.csp_violations.shouldBlockInline(element, .script, source, .{
            .nonce = if (nonce.len > 0) nonce else null,
            .parser_inserted = parser_inserted,
            .position = if (start) |at| .{ .line = at.line, .column = at.column } else null,
        })) {
            log.debug("CSP blocked inline SVG script", .{});
            return;
        }
    }

    const credentials_mode = scriptCredentialsMode(element);

    if (script_type == .importmap) {
        // Step 33.1: an external import map is not supported - queue an
        // element task to fire error at el.
        if (href != null) return queueErrorEventTask(element);
        // Step 34.2, "importmap": register it, with the document base URL
        // (step 34.1).
        const base_url = documentBaseUrlAlloc(allocator, document, element) orelse return;
        defer allocator.free(base_url);
        _ = registerInlineImportMap(allocator, document, source, base_url);
        return;
    }

    if (href) |raw| {
        // Step 33.3: an empty URL queues an element task to fire error at the
        // element - and fetches nothing: resolved, "" is the document's own
        // URL, which ran the page as script (execution-timing/137).
        if (raw.len == 0) return queueErrorEventTask(element);
        // Step 33.5: the URL, relative to the document base URL. Step 33.6:
        // failure queues the error event too.
        const base_url = documentBaseUrlAlloc(allocator, document, element) orelse return;
        defer allocator.free(base_url);
        // Encoding-parsed with the node document's encoding, as an HTML
        // script's src is (step 33.5 above).
        const url = (dom.encoding_parse.encodingParseAndSerializeAgainst(element.ctx.allocator, element, raw, base_url) catch null) orelse return queueErrorEventTask(element);
        defer element.ctx.allocator.free(url);

        // A script-inserted one is fetched in parallel and runs from the
        // task that delivers its response, as a force-async HTML script runs
        // "as soon as possible" (step 35.2) - not in the order it was
        // inserted, and never before a script whose fetch ended first
        // (execution-timing/136.html: a DOM-added external SVG script, its
        // response trickled over 2 s, runs after an in-order HTML script
        // inserted after it; Chrome 157, Firefox 160 and Safari 27.2 pass
        // 1/1). It was fetched synchronously at insertion and queued from
        // there, so it ran first. Blink and WebKit run SVG scripts through
        // the HTML script loader (SVGScriptElement's ScriptLoader).
        if (!from_parser_end_tag and loader == null) {
            if (startSvgScriptFetch(element, document, url, credentials_mode, documentEncoding(document))) return;
        }

        var fetched = fetchClassicScriptSource(allocator, loader, element, document, raw, url, documentEncoding(document));
        defer fetched.deinit();
        const response_url = fetched.final_url orelse url;
        if (from_parser_end_tag) {
            // A parser-blocking script, whose result is in hand: run it now.
            const body = fetched.body orelse return fireErrorEvent(allocator, element);
            runSvgScriptSource(document, element, body, response_url, response_url, true, fetched.muted, credentials_mode);
            fireLoadEvent(allocator, element);
        } else {
            // A script-inserted one runs from a task, as step 35's force-async
            // HTML scripts do.
            queueSvgScriptRun(element, fetched.body, response_url, fetched.muted, credentials_mode);
        }
        return;
    }

    // Step 36.3: an inline script runs immediately, with the document base URL
    // (step 34.1) as its base URL and the document's URL as its resource name.
    const base_url = documentBaseUrlAlloc(allocator, document, element) orelse return;
    defer allocator.free(base_url);
    runSvgScriptSource(document, element, source, documentUrl(document, element), base_url, false, false, credentials_mode);
}

/// A script-inserted external SVG script's run, queued: the element as
/// (address, slab generation), kept alive by the task, the fetched source
/// (owned), and its URL.
///
/// The task keeps its element until it has fired load at it, as the browsers'
/// pending script does (Blink's PendingScript traces Member<ScriptElementBase>
/// element_, WebKit's PendingScript holds Ref<ScriptElement>) and as Crane's
/// HTML script queues do (script_element.State.execution_root): a script that
/// removes its own element and lets every reference go still gets its load
/// event. The task once held only the address and generation, checked once
/// before the script ran - and load was fired at whatever took the freed slot
/// (crane/ed-svg-script-removed-gc.html).
const QueuedSvgScript = struct {
    element: *runtime.Instance,
    generation: u64,
    /// The element's wrapper, held from queueing until the task is done or
    /// dropped. Null with no engine behind the element's realm (nothing to
    /// collect it), or when holding it failed.
    element_root: ?engine.Owned = null,
    /// The element's counted reference beside `element_root`, from
    /// queueing to the task's end (refcount step 5d: the design's
    /// QueuedSvgScript GCReachableRef; WebKit's PendingScript holds
    /// `Ref<ScriptElement>`).
    element_ref: dom.node_holds.CountedRef = .{},
    /// Null for a failed fetch: the task fires error.
    source: ?[]u8,
    url: []u8,
    /// The script's muted errors.
    muted: bool,
    credentials_mode: fetch.internal.CredentialsMode = .same_origin,
    /// The node document whose load event the queued run delays, with its
    /// slab generation (embedded_content's delay holder): undelayed when the
    /// task is done or dropped, skipped for a document that is gone.
    delayed_document: ?*runtime.Instance = null,
    delayed_document_generation: u64 = 0,
    allocator: std.mem.Allocator,

    fn destroy(self: *QueuedSvgScript) void {
        const alloc = self.allocator;
        if (self.delayed_document) |document| {
            self.delayed_document = null;
            if (runtime.SlabAllocator.generationOf(document) == self.delayed_document_generation) dom.document_lifecycle.undelayLoadEvent(document);
        }
        const root = self.element_root;
        self.element_ref.release(self.element);
        if (self.source) |b| alloc.free(b);
        alloc.free(self.url);
        alloc.destroy(self);
        if (root) |value| value.release();
    }
};

fn queueSvgScriptRun(element: *runtime.Instance, body: ?[]const u8, url: []const u8, muted: bool, credentials_mode: fetch.internal.CredentialsMode) void {
    if (element.ctx.getOptionalEventLoop() == null) return;
    const alloc = runtime.allocatorOf(element);
    const task = alloc.create(QueuedSvgScript) catch return;
    task.* = .{
        .allocator = alloc,
        .element = element,
        .generation = runtime.SlabAllocator.generationOf(element),
        .source = if (body) |b| alloc.dupe(u8, b) catch null else null,
        .url = alloc.dupe(u8, url) catch {
            alloc.destroy(task);
            return;
        },
        .muted = muted,
        .credentials_mode = credentials_mode,
    };
    // The element lives until the task is done with it. Without the hold
    // (out of memory) the generation checks below still keep a freed
    // element from being run or fired at.
    if (element.ctx.hasEngine()) task.element_root = engine.retainValue(element.ctx, .{ .instance = element }) catch null;
    task.element_ref.take(element, dom.instance_bridge.getNodeBase(element));
    // The queued run delays its document's load event until it has run, as
    // HTML's force-async script does: "prepare the script element" step 35.2
    // appends it to the preparation-time document's "set of scripts that will
    // execute as soon as possible", which "the end" step 7 waits on. With the
    // load completed at the end of the parse when nothing delays it
    // (Document's completeLoadUnlessDelayed), the run of an external SVG
    // script an inline one inserted came after the load:
    // execution-timing/135.html (passes in Chrome, Firefox and Safari) wants
    // "external script #1" before onload.
    if (getNodeDocument(element)) |document| {
        task.delayed_document = document;
        task.delayed_document_generation = runtime.SlabAllocator.generationOf(document);
        dom.document_lifecycle.delayLoadEvent(document);
    }
    // The fetch's task (Fetch "queue a fetch task": a global task on the
    // networking task source given the element's global; lane queuetask1).
    dom.element_tasks.queueElementTask(element, .networking, &runQueuedSvgScript, task, &dropQueuedSvgScript) catch dropQueuedSvgScript(task);
}

fn dropQueuedSvgScript(data: ?*anyopaque) void {
    const task: *QueuedSvgScript = @ptrCast(@alignCast(data orelse return));
    task.destroy();
}

fn runQueuedSvgScript(data: ?*anyopaque) void {
    const task: *QueuedSvgScript = @ptrCast(@alignCast(data orelse return));
    // The hold goes after load is fired.
    defer task.destroy();
    // The teardown net: an element freed while queued - its realm's
    // teardown frees it whatever the task holds - has nobody left to run.
    if (runtime.SlabAllocator.generationOf(task.element) != task.generation) return;
    const document = getNodeDocument(task.element) orelse return;
    const allocator = task.element.ctx.allocator;
    const source = task.source orelse return fireErrorEvent(allocator, task.element);
    runSvgScriptSource(document, task.element, source, task.url, task.url, true, task.muted, task.credentials_mode);
    // Again after the script: the task's hold keeps the element through
    // anything the script does, but not through a teardown it starts.
    if (runtime.SlabAllocator.generationOf(task.element) != task.generation) return;
    fireLoadEvent(allocator, task.element);
}

/// Set `document`'s currentScript to `script`, returning what it was.
fn swapCurrentScript(document: *runtime.Instance, script: ?*runtime.Instance) ?*runtime.Instance {
    const lists = document_scripts.of(document) orelse return null;
    const old = lists.current_script;
    lists.current_script = script;
    return old;
}

/// HTML "execute the script element", classic step 6.2. A detached script
/// has itself (or an ordinary fragment) as its root and remains current.
fn currentScriptAtEntry(element: *runtime.Instance) ?*runtime.Instance {
    const root = Node.call_getRootNode(element, .notPassed()) catch return null;
    return if (root.stateAs(interfaces.ShadowRoot.State) != null) null else element;
}

/// "Scripting is enabled" for `document`.
fn scriptingEnabled(document: *runtime.Instance) bool {
    return document_scripts.scriptingEnabled(document);
}

/// Run `source` as a classic script for an SVG script element, with `url` as
/// its resource name, `base_url` as its base URL and `muted` as its muted
/// errors. The HTMLOrSVGScriptElement currentScript attribute uses the same
/// execution-entry shadow-root rule as HTML; clean-up's microtask checkpoint
/// follows. SVG 2, 15.9.1; HTML execute-script classic step 6.2.
fn runSvgScriptSource(document: *runtime.Instance, element: *runtime.Instance, source: []const u8, url: []const u8, base_url: []const u8, external: bool, muted: bool, credentials_mode: fetch.internal.CredentialsMode) void {
    const old_current_script = swapCurrentScript(document, currentScriptAtEntry(element));
    defer _ = swapCurrentScript(document, old_current_script);
    runClassicScriptText(element, document, source, url, base_url, if (external) url else null, muted, credentials_mode);
}

// =============================================================================
// Module scripts
// =============================================================================

/// The document's module map, as `module_script` sees it.
///
/// The map lives in the Document's internal state and dies with it: the first
/// store installs `disposeModuleMapEntry` as the document's module dispose
/// function, which is the only thing that frees a module script or a classic
/// script record. Keys are "<type>:<url>" for fetched scripts,
/// "inline:<address>" for inline ones - an inline module script is in no spec
/// map, but keeping it here gives it the same owner and the same lifetime as
/// everything it imports - and "classic:..." for classic script records.
fn documentModuleMap(document: *runtime.Instance) module_script.ModuleMap {
    return .{
        .context = document,
        .getFn = &documentModuleMapGet,
        .putFn = &documentModuleMapPut,
    };
}

fn documentModuleMapGet(context: *anyopaque, key: []const u8) ?*anyopaque {
    const document: *runtime.Instance = @ptrCast(@alignCast(context));
    return document_modules.getModule(document, key);
}

fn documentModuleMapPut(context: *anyopaque, key: []const u8, value: *anyopaque) bool {
    const document: *runtime.Instance = @ptrCast(@alignCast(context));
    document_modules.setModuleDisposeFunction(document, &disposeModuleMapEntry);
    document_modules.setModule(document, key, value) catch return false;
    return true;
}

fn documentResolveImport(context: *anyopaque, specifier: []const u8, base_url: []const u8) ?[]const u8 {
    const document: *runtime.Instance = @ptrCast(@alignCast(context));
    return document_modules.resolveImportSpecifier(document, specifier, base_url);
}

fn documentResolveIntegrity(context: *anyopaque, url: []const u8) ?[]const u8 {
    const document: *runtime.Instance = @ptrCast(@alignCast(context));
    return document_modules.resolveModuleIntegrity(document, url);
}

/// The module loading environment for a script element's node document.
fn moduleEnvironment(script_element: *runtime.Instance, document: *runtime.Instance) ?module_script.Environment {
    const module_allocator = document_modules.allocator(document) orelse return null;
    return .{
        .allocator = module_allocator,
        // The settings object is el's node document's relevant settings
        // object ("fetch an inline module script graph", "fetch an external
        // module script graph"): records are made, and run, in the
        // document's realm - not in el's, when el was created elsewhere.
        .context_instance = document,
        .map = documentModuleMap(document),
        .resolveImportFn = &documentResolveImport,
        .resolveIntegrityFn = &documentResolveIntegrity,
        // The element's script fetch options, for its graph's requests.
        .fetch_options = scriptFetchOptions(script_element, scriptCredentialsMode(script_element)),
    };
}

/// The module loading environment for a Window's document.
fn moduleEnvironmentForWindow(window: *runtime.Instance, document: *runtime.Instance) ?module_script.Environment {
    const module_allocator = document_modules.allocator(document) orelse return null;
    return .{
        .allocator = module_allocator,
        .context_instance = window,
        .map = documentModuleMap(document),
        .resolveImportFn = &documentResolveImport,
        .resolveIntegrityFn = &documentResolveIntegrity,
    };
}

/// The principal realm of `realm` (HTML's ShadowRealm integration): `realm`
/// itself, unless it is a ShadowRealm's - then the realm that created it,
/// followed through ShadowRealms made inside ShadowRealms. Its settings
/// supply a ShadowRealm's API base URL, origin and fetch client.
///
/// Spec: https://github.com/whatwg/html/pull/9893 ("principal realm")
fn principalRealm(realm: runtime.Context) runtime.Context {
    var principal = realm;
    while (principal.principal_realm) |creator| principal = creator;
    return principal;
}

/// The module loading environment for an import() in `realm`, whose
/// principal realm's global is `window`: the Window's document's - or, for a
/// ShadowRealm, its synthetic realm settings object's: a module map of its
/// own (`shadow_realm_map`, which the caller keeps for as long as it uses the
/// environment), no import map, and module records made in the ShadowRealm,
/// while URLs parse against the principal Window.
fn importEnvironment(
    realm: runtime.Context,
    window: *runtime.Instance,
    document: *runtime.Instance,
    shadow_realm_map: *ShadowRealmModuleMap,
) ?module_script.Environment {
    var env = moduleEnvironmentForWindow(window, document) orelse return null;
    if (principalRealm(realm) == realm) return env;
    shadow_realm_map.* = .{ .document = document, .realm = realm };
    env.map = shadow_realm_map.moduleMap();
    env.resolveImportFn = null;
    env.resolveIntegrityFn = null;
    env.realm_override = realm;
    return env;
}

/// A ShadowRealm's module map. Its entries live in the principal document's
/// module map, under keys that name the ShadowRealm's realm: the document
/// frees them with its own module scripts (a ShadowRealm cannot outlive its
/// principal Window's document in any way that could still import), and no
/// two realms share a module record.
const ShadowRealmModuleMap = struct {
    document: *runtime.Instance,
    realm: runtime.Context,

    fn moduleMap(self: *ShadowRealmModuleMap) module_script.ModuleMap {
        return .{ .context = self, .getFn = &get, .putFn = &put };
    }

    fn realmKey(self: *const ShadowRealmModuleMap, alloc: std.mem.Allocator, key: []const u8) ?[]u8 {
        return std.fmt.allocPrint(alloc, "shadowrealm:{x}:{s}", .{ @intFromPtr(self.realm), key }) catch null;
    }

    fn get(context: *anyopaque, key: []const u8) ?*anyopaque {
        const self: *ShadowRealmModuleMap = @ptrCast(@alignCast(context));
        const alloc = runtime.allocatorOf(self.document);
        const realm_key = self.realmKey(alloc, key) orelse return null;
        defer alloc.free(realm_key);
        return documentModuleMapGet(self.document, realm_key);
    }

    fn put(context: *anyopaque, key: []const u8, value: *anyopaque) bool {
        const self: *ShadowRealmModuleMap = @ptrCast(@alignCast(context));
        const alloc = runtime.allocatorOf(self.document);
        const realm_key = self.realmKey(alloc, key) orelse return false;
        defer alloc.free(realm_key);
        return documentModuleMapPut(self.document, realm_key, value);
    }
};

/// The Window whose realm `realm` is - its settings object's global object -
/// or null for a realm whose global is not a Window.
fn windowOfRealm(realm: runtime.Context) ?*runtime.Instance {
    const record = realm.getRealm() orelse return null;
    const global: *runtime.Instance = @ptrCast(@alignCast(record.global_object orelse return null));
    if (global.stateAs(interfaces.Window.State) == null) return null;
    return global;
}

/// HTML "report an exception" `value` (BORROWED) for the global of `realm`.
fn reportModuleException(realm: runtime.Context, value: runtime.JSValue) void {
    const window = windowOfRealm(realm) orelse return;
    const allocator = window.ctx.allocator;
    // Step 2: extract error information.
    const info = engine.extractErrorInformation(realm, value, allocator) catch return;
    defer allocator.free(info.message);
    defer allocator.free(info.filename);
    const extracted: runtime.ErrorInfo = .{
        .message = info.message,
        .filename = info.filename,
        .lineno = info.lineno,
        .colno = info.colno,
        .error_value = info.error_value,
    };
    _ = report_exception.reportErrorInfo(window, &extracted, .{});
}

// =============================================================================
// import() - HostLoadImportedModule for a dynamic import
// =============================================================================

/// The engine's module hooks for a Window agent: HostLoadImportedModule for
/// import(), finished with engine.finishDynamicImport, and
/// HostGetImportMetaProperties. The agent's creator installs them
/// (AgentOptions.hooks), beside rejected_promises.hooks.
pub const module_hooks: engine.HostHooks = .{
    .loadImportedModule = if (module_script.supported) loadImportedModule else null,
    .importMetaUrl = if (module_script.supported) module_script.importMetaUrl else null,
    .importMetaResolve = if (module_script.supported) importMetaResolve else null,
};

/// HTML HostGetImportMetaProperties steps 4-6, import.meta.resolve(specifier)
/// in a Window realm (or a ShadowRealm of one) - `HostHooks.importMetaResolve`:
/// resolve a module specifier given the module script whose settings object
/// is `realm`'s and whose base URL is `base_url` - the document's import map
/// first, then a URL-like specifier against the base URL. OWNED
/// (`allocator`), or null where the spec throws its TypeError.
///
/// Spec: https://html.spec.whatwg.org/multipage/webappapis.html#hostgetimportmetaproperties
fn importMetaResolve(host: ?*anyopaque, realm: runtime.Context, base_url: []const u8, specifier: []const u8, allocator: std.mem.Allocator) ?[]u8 {
    _ = host;
    const window = windowOfRealm(principalRealm(realm)) orelse return null;
    const document = interfaces.Window.get_document(window) catch return null;
    var shadow_realm_map: ShadowRealmModuleMap = undefined;
    const env = importEnvironment(realm, window, document, &shadow_realm_map) orelse return null;
    const url = module_script.resolve(&env, specifier, base_url) orelse return null;
    defer window.ctx.allocator.free(url);
    return allocator.dupe(u8, url) catch null;
}

/// FinishLoadingImportedModule for an import(): ends the host's hold on
/// `request`. (Only an engine with modules makes one.)
fn finishImport(request: *engine.ImportRequest, outcome: engine.DynamicImportOutcome) void {
    if (module_script.supported) engine.finishDynamicImport(request, outcome);
}

/// What an import()'s specifier resolves against: the referencing script's
/// base URL, or - with none - the settings object's API base URL, the
/// document's base URL as it is now.
const ImportBase = union(enum) {
    /// BORROWED for the call.
    url: []const u8,
    document,
};

/// HTML HostLoadImportedModule(referrer, moduleRequest, loadState: undefined,
/// payload) for an import() - `HostHooks.loadImportedModule`.
///
/// Spec: https://html.spec.whatwg.org/multipage/webappapis.html#hostloadimportedmodule
fn loadImportedModule(
    host: ?*anyopaque,
    realm: runtime.Context,
    referrer: engine.ImportReferrer,
    specifier: []const u8,
    type_attribute: ?[]const u8,
    request: *engine.ImportRequest,
) void {
    _ = host;
    // Steps 1-6: the settings object is the current one, unless the referrer
    // is a Script or Module Record: then referencingScript is its
    // [[HostDefined]], whose base URL the specifier resolves against. An event
    // handler's, eval's or a timer string's [[ScriptOrModule]] is null.
    const base: ImportBase = switch (referrer) {
        .module => |host_defined| if (module_script.scriptOf(realm, host_defined)) |script| .{ .url = script.base_url } else .document,
        .script => |host_defined| if (liveClassicScript(realm, host_defined)) |record| .{ .url = record.script.base_url } else .document,
        .realm => .document,
    };
    // Steps 5-6: fetchOptions - the default classic script fetch options,
    // or the new descendant script fetch options for referencingScript's
    // fetch options (its nonce and referrer policy: a nonce'd script's
    // import() passes a nonce-based script-src).
    const options: module_script.FetchOptions = switch (referrer) {
        .module => |host_defined| if (module_script.scriptOf(realm, host_defined)) |script| script.descendantFetchOptions() else .{},
        .script => |host_defined| if (liveClassicScript(realm, host_defined)) |record| record.script.descendantFetchOptions() else .{},
        .realm => .{},
    };
    loadImport(realm, base, specifier, type_attribute, options, request);
}

/// HostLoadImportedModule from step 7 on, for the request of an import() in
/// `realm`: every path finishes `request` (engine.finishDynamicImport).
fn loadImport(realm: runtime.Context, base: ImportBase, specifier: []const u8, type_attribute: ?[]const u8, options: module_script.FetchOptions, request: *engine.ImportRequest) void {
    // The settings object's global: a Window - for a ShadowRealm, its
    // principal realm's (its synthetic realm settings object's API base URL
    // and fetch client are that realm's).
    const window = windowOfRealm(principalRealm(realm)) orelse return finishImportWithTypeError(realm, request, "import() is not supported here");
    const document = interfaces.Window.get_document(window) catch
        return finishImportWithTypeError(realm, request, "import() has no document to load for");
    var shadow_realm_map: ShadowRealmModuleMap = undefined;
    const env = importEnvironment(realm, window, document, &shadow_realm_map) orelse
        return finishImportWithTypeError(realm, request, "import() has no document to load for");

    // Steps 7.1.4-7.1.5 (for the one request an import() makes): an
    // unsupported type is a TypeError.
    const module_type = module_script.moduleTypeFromAttribute(type_attribute) orelse
        return finishImportWithTypeError(realm, request, "Unsupported module type");

    // Steps 8-9: resolve a module specifier against the referrer's base URL,
    // or reject with its TypeError.
    const document_base = switch (base) {
        .url => null,
        .document => documentBaseUrlAlloc(window.ctx.allocator, document, window),
    };
    defer if (document_base) |b| window.ctx.allocator.free(b);
    const base_url = switch (base) {
        .url => |url| url,
        .document => document_base orelse "",
    };
    const url = module_script.resolve(&env, specifier, base_url) orelse
        return finishImportWithTypeError(realm, request, "Failed to resolve module specifier");
    defer window.ctx.allocator.free(url);

    // Step 14: fetch a single imported module script. A Window's starts
    // its request now and completes from a task - or from a microtask when
    // every module is in the map already (module_script Client). A
    // ShadowRealm's still fetches from a task, synchronously.
    if (window.ctx.getOptionalEventLoop() == null)
        return finishImportWithTypeError(realm, request, "No event loop to load the module on");
    const import_referrer = switch (base) {
        .url => base_url,
        .document => "",
    };
    // Window imports start their request below, borrowing the referring URL.
    // The deferred ShadowRealm path keeps it beside the task's URL and nonce.
    const task = DynamicImportTask.create(realm, window, url, module_type, options, request, if (env.realm_override != null) import_referrer else "") catch
        return finishImportWithTypeError(realm, request, "Out of memory");
    // The loader owns Window imports at preparation time, so an immediate
    // stop() snapshots them before their asynchronous kickoff task.
    if (env.realm_override == null) {
        const loader = documentModuleLoader(document, env) orelse {
            task.destroy();
            return finishImportWithTypeError(realm, request, "Out of memory loading module");
        };
        task.document_root = engine.retainValue(document.ctx, .{ .instance = document }) catch {
            task.destroy();
            return finishImportWithTypeError(realm, request, "Out of memory loading module");
        };
        task.document = document;
        task.document_ref.take(document, dom.instance_bridge.getNodeBase(document));
        // HostLoadImportedModule: each imported URL takes its own map entry.
        var import_options = options;
        import_options.integrity = env.resolveIntegrity(url);
        loader.startWithReferrer(task.url, task.module_type, null, import_options, import_referrer, .{
            .context = task,
            .done = dynamicModuleGraphDone,
            .gone = dynamicModuleGraphGone,
            .aborted = dynamicModuleGraphAborted,
            // A graph wholly in the module map settles in microtasks
            // (microtasks/basic.any.html; see Client).
            .settle_cached_in_microtask = true,
        }) catch {
            task.destroy();
            return finishImportWithTypeError(realm, request, "Failed to start module fetch");
        };
        return;
    }
    // The ShadowRealm's import: a task of its principal realm's Window, named
    // as a global task's (lane queuetask1), whose steps fetch the module and
    // finish the import.
    runtime.global_tasks.queueGlobalTask(window, .internal, &runDynamicImport, task, &dropDynamicImport) catch dropDynamicImport(task);
}

/// FinishLoadingImportedModule with ThrowCompletion(a new TypeError).
fn finishImportWithTypeError(realm: runtime.Context, request: *engine.ImportRequest, message: []const u8) void {
    const exception = engine.createSimpleException(realm, .TypeError, message) catch
        return finishImport(request, .{ .failure = runtime.JSValue.jsUndefined });
    defer exception.release();
    finishImport(request, .{ .failure = exception.value });
}

const DynamicImportTask = struct {
    /// The realm import() was called in: the module records are made, and
    /// the task runs, in it.
    realm: runtime.Context,
    /// The importing Window - the principal realm's, for a ShadowRealm - as
    /// (address, slab generation).
    window: *runtime.Instance,
    generation: u64,
    /// Owned (c_allocator).
    url: []const u8,
    module_type: module_script.ModuleType,
    /// The fetch options the import's requests carry (steps 5-6).
    /// Nonempty nonce/referrer strings are owned, using c_allocator.
    nonce: []const u8,
    referrer: []const u8,
    referrer_policy: fetch.internal.ReferrerPolicy,
    credentials_mode: fetch.internal.CredentialsMode,
    /// The host's until finished.
    request: *engine.ImportRequest,
    document_root: ?engine.Owned = null,
    /// The document's counted reference beside `document_root`, and the
    /// document it is on (refcount step 5d).
    document_ref: dom.node_holds.CountedRef = .{},
    document: ?*runtime.Instance = null,
    allocator: std.mem.Allocator,

    fn create(realm: runtime.Context, window: *runtime.Instance, url: []const u8, module_type: module_script.ModuleType, options: module_script.FetchOptions, request: *engine.ImportRequest, referrer: []const u8) !*DynamicImportTask {
        const allocator = runtime.allocatorOf(window);
        const task = try allocator.create(DynamicImportTask);
        errdefer allocator.destroy(task);
        const owned_url = try allocator.dupe(u8, url);
        errdefer allocator.free(owned_url);
        const nonce: []const u8 = if (options.nonce.len > 0) try allocator.dupe(u8, options.nonce) else "";
        errdefer if (nonce.len > 0) allocator.free(nonce);
        const owned_referrer: []const u8 = if (referrer.len > 0) try allocator.dupe(u8, referrer) else "";
        errdefer if (owned_referrer.len > 0) allocator.free(owned_referrer);
        task.* = .{
            .allocator = allocator,
            .realm = realm,
            .window = window,
            .generation = runtime.SlabAllocator.generationOf(window),
            .url = owned_url,
            .module_type = module_type,
            .nonce = nonce,
            .referrer = owned_referrer,
            .referrer_policy = options.referrer_policy,
            .credentials_mode = options.credentials_mode,
            .request = request,
        };
        return task;
    }

    fn destroy(self: *DynamicImportTask) void {
        const alloc = self.allocator;
        const root = self.document_root;
        if (self.document) |document| self.document_ref.release(document);
        alloc.free(self.url);
        if (self.nonce.len > 0) alloc.free(self.nonce);
        if (self.referrer.len > 0) alloc.free(self.referrer);
        alloc.destroy(self);
        if (root) |value| value.release();
    }
};

// Only test builds include these checks. ShadowRealm.importValue always
// starts with default fetch options, so script cannot construct the
// include-mode case itself. An ordinary Window import supplies a real
// request to exercise the deferred task without requiring a snapshot.
pub const deferred_import_test_cases = if (@import("builtin").is_test) struct {
    pub fn forDrop(realm: runtime.Context, window: *runtime.Instance, request: *engine.ImportRequest) !runtime.EventLoopTask {
        const task = try DynamicImportTask.create(realm, window, "https://sc2.test/imported.js", .javascript, .{ .nonce = "sc2-native-nonce" }, request, "https://sc2.test/referring.js");
        errdefer task.destroy();
        try retainedOptions(task);
        return .{ .callback = &runDynamicImport, .context = task, .drop = &dropDynamicImport, .source = .internal };
    }

    pub fn retainedOptions(data: ?*anyopaque) !void {
        const original: *DynamicImportTask = @ptrCast(@alignCast(data orelse return error.NoImportTask));
        try std.testing.expect(original.referrer.len > 0);
        for ([_]fetch.internal.CredentialsMode{ .include, .same_origin }) |mode| {
            var options: module_script.FetchOptions = .{ .credentials_mode = mode, .nonce = "sc2-native-nonce" };
            // The copy only borrows the request while this test inspects it.
            // destroy frees its strings; only the original task's drop may
            // finish the engine's actual request.
            const copy = try DynamicImportTask.create(original.realm, original.window, original.url, original.module_type, options, original.request, original.referrer);
            defer copy.destroy();
            options.credentials_mode = .omit;
            try std.testing.expectEqual(mode, copy.credentials_mode);
            try std.testing.expectEqualStrings(original.referrer, copy.referrer);
            try std.testing.expect(copy.referrer.ptr != original.referrer.ptr);
        }
    }
} else struct {};

fn dropDynamicImport(data: ?*anyopaque) void {
    const task: *DynamicImportTask = @ptrCast(@alignCast(data orelse return));
    finishImport(task.request, .{ .failure = runtime.JSValue.jsUndefined });
    task.destroy();
}

fn runDynamicImport(data: ?*anyopaque) void {
    const task: *DynamicImportTask = @ptrCast(@alignCast(data orelse return));
    defer task.destroy();

    // The importing Window is gone: finishing still releases the request's
    // owners. The protocol has no release-only cancellation operation.
    if (runtime.SlabAllocator.generationOf(task.window) != task.generation)
        return finishImport(task.request, .{ .failure = runtime.JSValue.jsUndefined });

    engine.runTaskInRealm(task.realm, dynamicImportSteps, task) catch
        finishImport(task.request, .{ .failure = runtime.JSValue.jsUndefined });
}

/// The fetch task: fetch a single imported module script and its
/// descendants, link, then FinishLoadingImportedModule - ContinueDynamicImport
/// (evaluate, and settle with the namespace or the reason) is the engine's.
fn dynamicImportSteps(data: ?*anyopaque) void {
    const task: *DynamicImportTask = @ptrCast(@alignCast(data.?));
    const realm = task.realm;
    const document = interfaces.Window.get_document(task.window) catch
        return finishImportWithTypeError(realm, task.request, "import() has no document to load for");
    var shadow_realm_map: ShadowRealmModuleMap = undefined;
    var env = importEnvironment(realm, task.window, document, &shadow_realm_map) orelse
        return finishImportWithTypeError(realm, task.request, "import() has no document to load for");
    // The import's fetch options (HostLoadImportedModule steps 5-6).
    env.fetch_options = .{ .nonce = task.nonce, .referrer_policy = task.referrer_policy, .credentials_mode = task.credentials_mode };
    env.referrer = task.referrer;

    // A null graph is a failed fetch: TypeError.
    const graph = module_script.fetchImportedModuleScriptGraph(&env, task.url, task.module_type) orelse
        return finishImportWithTypeError(realm, task.request, "Failed to fetch dynamically imported module");

    finishImportWithGraph(realm, task.request, graph);
}

/// FinishLoadingImportedModule for an import() whose graph loaded: a graph
/// that could not be loaded or linked rejects with its error to rethrow;
/// else the engine continues with its record (ContinueDynamicImport: link,
/// evaluate, settle).
///
/// Around it, Long Animation Frames "record module script execution start
/// time" given the graph - the module script import() runs - FOLLOWING THE
/// SINGLE SHIPPER (golden rule 2; the integrator's ruling, 4:55 PM ET
/// 2026-11-28): LoAF hooks only HTML "run a module script", and an import()
/// evaluates its module from a promise job, but Chrome runs the loaded
/// graph as a module script (third_party/blink/renderer/core/script/
/// dynamic_module_resolver.cc at Chromium 0fcbac3e6eb0,
/// DynamicImportTreeClient::NotifyModuleTreeLoadFinished step 9, "set
/// promise to the result of running a module script given result and
/// true"), whose ModuleScript::RunScriptOnScriptStateAndReturnValueWith
/// ImportPhase opens probe::EvaluateScriptBlock - the module-script entry
/// AnimationFrameTimingMonitor records (core/script/module_script.cc) -
/// before V8ScriptRunner::EvaluateModule rethrows a graph's error (BSD-3;
/// read, not copied). So the entry is opened for an error to rethrow too,
/// and `leave` ends it on every path: the evaluation completed, threw or
/// rejected.
fn finishImportWithGraph(realm: runtime.Context, request: *engine.ImportRequest, graph: *module_script.ModuleScript) void {
    const timing = dom.script_timing.recordModuleScriptExecutionStartTime(realm, graph.base_url);
    defer dom.script_timing.leave(timing);
    if (graph.error_to_rethrow) |reason| return finishImport(request, .{ .failure = reason.value });
    const record = graph.record orelse
        return finishImportWithTypeError(realm, request, "Failed to load dynamically imported module");
    finishImport(request, .{ .module = record });
}

fn dynamicModuleGraphDone(data: *anyopaque, result: ?*module_script.ModuleScript) void {
    const task: *DynamicImportTask = @ptrCast(@alignCast(data));
    defer task.destroy();
    const graph = result orelse return finishImportWithTypeError(task.realm, task.request, "Failed to fetch dynamically imported module");
    finishImportWithGraph(task.realm, task.request, graph);
}

/// The import's document was destroyed - its frame removed, its page
/// navigated away from and not kept, its Browser ended - or its graph's task
/// or realm went: the import is discarded, and its promise never settles.
///
/// HTML "destroy a document" aborts the document ("abort a document" step 2:
/// "Cancel any instances of the fetch algorithm in the context of document,
/// discarding any tasks queued for them") and removes its tasks (step 5), so
/// FinishLoadingImportedModule never runs. Golden rule 2, the browsers split
/// three ways on a removed frame's pending import() with a reaction from the
/// parent's realm (lane conf5's probe, 2026-12-11; Crane test
/// crane/dw-module-cancellation.html): Chrome 157 never settles it -
/// DynamicImportTreeClient::NotifyModuleTreeLoadFinished returns once the
/// modulator's context is gone, its ScriptPromiseResolver detached
/// (third_party/blink/renderer/core/script/dynamic_module_resolver.cc
/// @6da49689af64); Firefox 161 rejects it with undefined -
/// ModuleLoaderBase::Shutdown -> CancelAndClearDynamicImports ->
/// ModuleLoaderBase::Cancel -> FinishLoadingImportedModuleFailed(payload,
/// undefined) (js/loader/ModuleLoaderBase.cpp @ac8810dd11f4); Safari (WebKit
/// 22625) rejects it with a TypeError, "Importing a module script failed." -
/// ScriptModuleLoader::notifyFinished's errorOccurred() path
/// (Source/WebCore/bindings/js/ScriptModuleLoader.cpp @2a9ed3771cc6).
/// Rejecting has a majority, what it rejects with has none, and the two are
/// not one browser's behaviour: the spec, as Chrome ([ruling conf5-2]). The
/// discard lets the request's context and resolver go
/// (engine.discardDynamicImport), so a never-settled import holds nothing.
fn dynamicModuleGraphGone(data: *anyopaque) void {
    const task: *DynamicImportTask = @ptrCast(@alignCast(data));
    defer task.destroy();
    engine.discardDynamicImport(task.request);
}

/// The import's live document was aborted - window.stop(), document.open()'s
/// "stop loading" while the document's navigable navigates (its step 8), or
/// the abort of the document a navigation leaves - and its graph canceled:
/// the import rejects with a TypeError of its realm, as an import whose fetch
/// failed does (HostLoadImportedModule step 14.2, moduleScript null).
///
/// The spec discards the fetch's tasks there too, and the promise would never
/// settle; the browsers reject it at once (lane conf5's probe, 2026-12-11;
/// Crane test crane/dw-module-cancellation.html). window.stop(), and
/// document.open() while the frame navigates: Chrome 157 ("Failed to fetch
/// dynamically imported module"), Firefox 161 and Safari (WebKit 22625) all
/// reject with a TypeError of the import's realm. A navigation away: Firefox
/// and Safari reject with that TypeError, Chrome leaves it pending - the
/// majority. Golden rule 2, the browsers over the spec text with no newer
/// spec ([ruling conf5-2]). document.open() with no navigation in progress
/// aborts nothing (its step 8), and all three load the import.
fn dynamicModuleGraphAborted(data: *anyopaque) void {
    const task: *DynamicImportTask = @ptrCast(@alignCast(data));
    defer task.destroy();
    finishImportWithTypeError(task.realm, task.request, "Failed to fetch dynamically imported module");
}

// =============================================================================
// Module script elements
// =============================================================================

/// Prepare step 33.11 "module": fetch an external module script graph, and
/// mark the element ready with the result.
///
/// Spec: https://html.spec.whatwg.org/multipage/webappapis.html#fetch-a-module-script-tree
fn prepareExternalModuleScript(script_element: *runtime.Instance, document: *runtime.Instance, url: []const u8) bool {
    setResult(script_element, .null);
    var env = moduleEnvironment(script_element, document) orelse return false;
    // Prepare the script element step 33.11: only an ABSENT attribute
    // falls back to the import map. An explicit empty attribute wins.
    if (getAttribute(script_element, "integrity") == null)
        env.fetch_options.integrity = env.resolveIntegrity(url);
    if (script_element.ctx.getOptionalEventLoop() != null) {
        const loader = documentModuleLoader(document, env) orelse return false;
        return startModuleElementGraph(loader, script_element, document, url, null, env.fetch_options);
    }
    // Engine-less native contexts have no event loop; worker graph callers
    // retain their separately owned synchronous entry points.
    if (module_script.fetchExternalModuleScriptGraph(&env, url)) |graph| setResult(script_element, moduleResult(graph));
    return false;
}

/// Prepare step 34 "module": fetch an inline module script graph.
///
/// Spec: https://html.spec.whatwg.org/multipage/webappapis.html#fetch-an-inline-module-script-graph
/// `start` is where `source` starts in the document (prepare's `start`).
fn prepareInlineModuleScript(script_element: *runtime.Instance, document: *runtime.Instance, source: []const u8, start: engine.SourcePosition, base_url: []const u8) bool {
    setResult(script_element, .null);
    const env = moduleEnvironment(script_element, document) orelse return false;

    // Step 1: create a JavaScript module script - a parse error is kept on it.
    // (Where the engine has no modules there is none: the result stays null.)
    // Its text is embedded in the document: what it throws reports the
    // document's lines (evaluation-error-5.html).
    const script = module_script.createJavaScriptModuleScript(&env, source, start, base_url) catch return false;

    // Owned by the document from here on, like every fetched module script.
    // Its key is its address: unique in the map, which holds every inline
    // script it is given until the document goes. (A process-wide counter
    // numbered them, read and bumped from every Browser's thread.)
    var key_buf: [32]u8 = undefined;
    const key = std.fmt.bufPrint(&key_buf, "inline:{x}", .{@intFromPtr(script)}) catch |err| invariant.unexpected(err, @src());
    if (!env.map.putFn(env.map.context, key, @ptrCast(script))) {
        script.destroy();
        return false;
    }

    // Step 2: fetch the descendants of and link it.
    if (script_element.ctx.getOptionalEventLoop() != null) {
        const loader = documentModuleLoader(document, env) orelse return false;
        return startModuleElementGraph(loader, script_element, document, key, script, env.fetch_options);
    }
    if (module_script.fetchDescendantsAndLink(&env, script)) |graph| setResult(script_element, moduleResult(graph));
    return false;
}

/// HTML "fetch a modulepreload module script graph" for `link`, a link
/// element whose node document is `document` (the modulepreload link type's
/// step 14, style_sheet_loading): fetch a single module script of `url`
/// through the document's module loader, so that the module enters the
/// document's module map - a later import of the URL finds it, or joins its
/// fetch - and `client.done` hears the result (null, or the module script).
/// False when the fetch could not start (no event loop, no memory): nothing
/// of `client` runs then.
pub fn fetchModulePreload(
    document: *runtime.Instance,
    link: *runtime.Instance,
    url: []const u8,
    destination: fetch.internal.Destination,
    options: module_script.FetchOptions,
    client: module_script.AsyncModuleLoader.Client,
) bool {
    if (!module_script.supported) return false;
    if (link.ctx.getOptionalEventLoop() == null) return false;
    const module_allocator = document_modules.allocator(document) orelse return false;
    const env: module_script.Environment = .{
        .allocator = module_allocator,
        .context_instance = link,
        .map = documentModuleMap(document),
        .resolveImportFn = &documentResolveImport,
        .resolveIntegrityFn = &documentResolveIntegrity,
    };
    const loader = documentModuleLoader(document, env) orelse return false;
    loader.startModulePreload(url, destination, options, client) catch return false;
    return true;
}

fn documentModuleLoader(document: *runtime.Instance, env: module_script.Environment) ?*module_script.AsyncModuleLoader {
    if (document_modules.getLoader(document)) |loader| return @ptrCast(@alignCast(loader));
    const loader = module_script.AsyncModuleLoader.create(env, document) catch return null;
    document_modules.setLoader(document, loader, &disposeModuleLoader) catch {
        loader.destroy();
        return null;
    };
    return loader;
}

fn disposeModuleLoader(data: *anyopaque) void {
    const loader: *module_script.AsyncModuleLoader = @ptrCast(@alignCast(data));
    loader.destroy();
}

fn prepareAbortModuleFetches(document: *runtime.Instance) bool {
    const data = document_modules.getLoader(document) orelse return false;
    const loader: *module_script.AsyncModuleLoader = @ptrCast(@alignCast(data));
    return loader.prepareAbort();
}

fn abortPreparedModuleFetches(document: *runtime.Instance) void {
    const data = document_modules.getLoader(document) orelse return;
    const loader: *module_script.AsyncModuleLoader = @ptrCast(@alignCast(data));
    loader.abortPrepared();
}

fn discardRealmModuleFetches(realm: runtime.Context) void {
    document_modules.visitRealmLoaders(realm, &discardModuleLoader, null);
}

fn discardModuleLoader(data: *anyopaque, _: ?*anyopaque) void {
    const loader: *module_script.AsyncModuleLoader = @ptrCast(@alignCast(data));
    loader.discard();
}

const ModuleElementGraph = struct {
    allocator: std.mem.Allocator,
    element: *runtime.Instance,
    element_generation: u64,
    document: *runtime.Instance,
    document_generation: u64,
    /// Independent roots; releasing one owner never releases the queue's.
    element_root: engine.Owned,
    document_root: engine.Owned,
    /// Their counted references, beside the roots, for the graph's whole
    /// fetch (refcount step 5d).
    element_ref: dom.node_holds.CountedRef = .{},
    document_ref: dom.node_holds.CountedRef = .{},

    fn destroy(self: *ModuleElementGraph) void {
        const allocator = self.allocator;
        const element_root = self.element_root;
        const document_root = self.document_root;
        self.element_ref.release(self.element);
        self.document_ref.release(self.document);
        allocator.destroy(self);
        element_root.release();
        document_root.release();
    }

    fn done(data: *anyopaque, result: ?*module_script.ModuleScript) void {
        const self: *ModuleElementGraph = @ptrCast(@alignCast(data));
        defer self.destroy();
        if (runtime.SlabAllocator.generationOf(self.element) != self.element_generation or
            runtime.SlabAllocator.generationOf(self.document) != self.document_generation) return;
        setResult(self.element, if (result) |script| moduleResult(script) else .null);
        // Graph completion is a queued task in its realm. Inline modules
        // likewise never execute during the preparation call.
        markReadyNow(self.allocator, self.element, self.document);
    }

    fn gone(data: *anyopaque) void {
        const self: *ModuleElementGraph = @ptrCast(@alignCast(data));
        discardUndeliveredScript(self.element, self.element_generation, self.document, self.document_generation);
        self.destroy();
    }
};

fn startModuleElementGraph(loader: *module_script.AsyncModuleLoader, element: *runtime.Instance, document: *runtime.Instance, url: []const u8, inline_script: ?*module_script.ModuleScript, options: module_script.FetchOptions) bool {
    const element_root = engine.retainValue(element.ctx, .{ .instance = element }) catch return false;
    const document_root = engine.retainValue(document.ctx, .{ .instance = document }) catch {
        element_root.release();
        return false;
    };
    const graph_alloc = runtime.allocatorOf(element);
    const owner = graph_alloc.create(ModuleElementGraph) catch {
        element_root.release();
        document_root.release();
        return false;
    };
    owner.* = .{
        .allocator = graph_alloc,
        .element = element,
        .element_generation = runtime.SlabAllocator.generationOf(element),
        .document = document,
        .document_generation = runtime.SlabAllocator.generationOf(document),
        .element_root = element_root,
        .document_root = document_root,
    };
    owner.element_ref.take(element, dom.instance_bridge.getNodeBase(element));
    owner.document_ref.take(document, dom.instance_bridge.getNodeBase(document));
    loader.start(url, .javascript, inline_script, options, .{
        .context = owner,
        .done = ModuleElementGraph.done,
        .gone = ModuleElementGraph.gone,
        .element = element,
    }) catch {
        owner.destroy();
        return false;
    };
    return true;
}

/// A script element result holding a module script - the loader's, which
/// the document's module map owns.
fn moduleResult(script: *module_script.ModuleScript) ScriptResult {
    return .{ .module_script = script };
}

/// Set the element's result; a no-op for an object that is no HTML script
/// element.
fn setResult(script_element: *runtime.Instance, result: ScriptResult) void {
    if (script_element_state.of(script_element)) |state| state.result = result;
}

/// Execute step 6 "module": run the module script given by el's result.
///
/// Spec: https://html.spec.whatwg.org/multipage/webappapis.html#run-a-module-script
fn runModuleScript(script_element: *runtime.Instance, document: *runtime.Instance) void {
    const state = script_element_state.of(script_element) orelse return;
    const script: *module_script.ModuleScript = switch (state.result) {
        .module_script => |m| m,
        else => return,
    };
    const env = moduleEnvironment(script_element, document) orelse return;
    const realm = env.realm();

    // Step 3: Long Animation Frames "record module script execution start
    // time" given script - its entry point; ended by step 9's checkpoint, or
    // by `leave` after it.
    const timing = dom.script_timing.recordModuleScriptExecutionStartTime(realm, script.base_url);
    defer dom.script_timing.leave(timing);

    // Step 5: prepare to run script given settings.
    const scope = engine.prepareToRunScript(realm) catch return;
    // Step 9: clean up after running script - after the report, so it comes
    // before the microtask checkpoint, as a classic script's does.
    defer engine.cleanUpAfterRunningScript(scope);

    // Steps 6-8.
    switch (module_script.run(&env, script)) {
        .ok => {},
        // Steps 6-7 settled the evaluation promise with a rejection (an
        // error to rethrow, or a graph with no top-level await that threw):
        // step 8, "upon rejection of evaluationPromise with reason, report
        // an exception" - a reaction, so the report is a promise job that
        // runs in step 9's checkpoint, after the microtasks evaluation
        // queued, with no checkpoint between its error listeners
        // (microtasks/checkpoint-after-window-onerror-module.html; the
        // worker's runModuleScript does the same).
        .report => |exception| {
            defer exception.release();
            const promise = engine.createRejectedPromise(realm, exception.value) catch {
                // Fallback: no promise could be made (out of memory, an
                // engine failure) - report now rather than not at all.
                reportModuleException(realm, exception.value);
                return;
            };
            defer promise.release();
            reportModuleRejectionLater(realm, promise.value);
        },
        // Step 8 "upon rejection" of a promise still waiting on top-level
        // await: react to it, and report the reason if it rejects.
        .pending => |promise| {
            defer promise.release();
            reportModuleRejectionLater(realm, promise.value);
        },
    }
}

/// A top-level-await evaluation promise's reaction data. The Window is held
/// as (address, slab generation): the reaction runs whenever the promise
/// settles, and the slab reuses a freed Window's slot.
const PendingModuleEvaluation = struct {
    allocator: std.mem.Allocator,
    realm: runtime.Context,
    global: *runtime.Instance,
    generation: u64,

    const steps: engine.PromiseReactionSteps = .{
        .fulfilled = settled,
        .rejected = rejected,
        .dropped = dropped,
    };

    fn settled(data: ?*anyopaque, _: runtime.JSValue) void {
        dropped(data);
    }

    /// Fulfilled, or ended without a step (the realm ended first): freed.
    fn dropped(data: ?*anyopaque) void {
        const pending: *PendingModuleEvaluation = @ptrCast(@alignCast(data orelse return));
        const alloc = pending.allocator;
        alloc.destroy(pending);
    }

    fn rejected(data: ?*anyopaque, reason: runtime.JSValue) void {
        const pending: *PendingModuleEvaluation = @ptrCast(@alignCast(data orelse return));
        const alloc = pending.allocator;
        defer alloc.destroy(pending);
        if (runtime.SlabAllocator.generationOf(pending.global) != pending.generation) return;
        reportModuleException(pending.realm, reason);
    }
};

fn reportModuleRejectionLater(realm: runtime.Context, promise: runtime.JSValue) void {
    const global = windowOfRealm(realm) orelse return;
    const alloc = runtime.allocatorOf(global);
    const pending = alloc.create(PendingModuleEvaluation) catch return;
    pending.* = .{ .allocator = alloc, .realm = realm, .global = global, .generation = runtime.SlabAllocator.generationOf(global) };
    engine.reactToPromise(realm, promise, &PendingModuleEvaluation.steps, pending) catch {
        alloc.destroy(pending);
    };
}

/// Check if a specifier looks like a URL (starts with /, ./, ../, or has a scheme)
fn isUrlLikeSpecifier(specifier: []const u8) bool {
    if (specifier.len == 0) return false;

    // Starts with /
    if (specifier[0] == '/') return true;

    // Starts with ./ or ../
    if (specifier.len >= 2 and specifier[0] == '.') {
        if (specifier[1] == '/') return true;
        if (specifier.len >= 3 and specifier[1] == '.' and specifier[2] == '/') return true;
    }

    // Has a scheme (e.g., https://, http://)
    if (std.mem.indexOf(u8, specifier, "://") != null) return true;

    return false;
}

// =============================================================================
// Helper Functions
// =============================================================================

/// Check if element has async attribute
fn hasAsyncAttribute(element: *runtime.Instance) bool {
    return hasAttribute(element, "async");
}

/// Check if element has defer attribute
fn hasDeferAttribute(element: *runtime.Instance) bool {
    return hasAttribute(element, "defer");
}

/// Check if element has src attribute
fn hasSrcAttribute(element: *runtime.Instance) bool {
    return hasAttribute(element, "src");
}

/// Get src attribute value
fn getSrcAttribute(element: *runtime.Instance) []const u8 {
    return getAttribute(element, "src") orelse "";
}

/// Check if element has nomodule attribute
fn hasNoModuleAttribute(element: *runtime.Instance) bool {
    return hasAttribute(element, "nomodule");
}

/// Borrow the private nonce slot, not the hidden content attribute.
/// Spec: https://html.spec.whatwg.org/multipage/urls-and-fetching.html#attr-nonce
fn getNonceAttribute(element: *runtime.Instance) []const u8 {
    const data = dom.element_data.of(element) orelse return "";
    const namespace = data.namespaceSlice() orelse return "";
    return dom.attribute_change_steps.readForAttribute(element, namespace, "nonce") orelse "";
}

/// Check if element has event attribute (obsolete)
fn hasEventAttribute(element: *runtime.Instance) bool {
    return hasAttribute(element, "event");
}

/// Get event attribute value
fn getEventAttribute(element: *runtime.Instance) []const u8 {
    return getAttribute(element, "event") orelse "";
}

/// Check if element has for attribute (obsolete)
fn hasForAttribute(element: *runtime.Instance) bool {
    return hasAttribute(element, "for");
}

/// Get for attribute value
fn getForAttribute(element: *runtime.Instance) []const u8 {
    return getAttribute(element, "for") orelse "";
}

/// Generic attribute check
fn hasAttribute(element: *runtime.Instance, name: []const u8) bool {
    return getAttributeNS(element, null, name) != null;
}

/// HTML blocking attributes: an explicit render token or the script's
/// implicit condition, using its prepared type rather than its current type
/// attribute. Force-async does not participate in the implicit condition.
pub fn isPotentiallyRenderBlocking(element: *runtime.Instance) bool {
    if (dom.document_rendering.hasRenderToken(getAttribute(element, "blocking") orelse "")) return true;
    const state = script_element_state.of(element) orelse return false;
    return state.script_type == .classic and state.parser_document != null and
        !hasAsyncAttribute(element) and !hasDeferAttribute(element);
}

/// Generic attribute getter, for an attribute in no namespace.
fn getAttribute(element: *runtime.Instance, name: []const u8) ?[]const u8 {
    return getAttributeNS(element, null, name);
}

/// The value of `element`'s attribute with this namespace and local name.
/// Borrowed from the element's attribute list: valid until it changes.
/// (There is at most one such attribute; DOM "get an attribute by namespace
/// and local name".)
fn getAttributeNS(element: *runtime.Instance, namespace: ?[]const u8, name: []const u8) ?[]const u8 {
    const count = dom.element_attributes.count(element);
    var index: usize = 0;
    while (index < count) : (index += 1) {
        const attr = dom.element_attributes.at(element, index) orelse continue;
        if (!std.mem.eql(u8, attr.local_name, name)) continue;
        const same_namespace = if (namespace) |ns|
            attr.namespace != null and std.mem.eql(u8, attr.namespace.?, ns)
        else
            attr.namespace == null;
        if (same_namespace) return attr.value;
    }
    return null;
}

/// Get the language attribute value (obsolete)
fn getLanguageAttribute(element: *runtime.Instance) []const u8 {
    return getAttribute(element, "language") orelse "";
}

/// Determine script type from type attribute
/// Spec: https://html.spec.whatwg.org/multipage/scripting.html#prepare-the-script-element (steps 8-13)
fn determineScriptType(element: *runtime.Instance) ScriptType {
    return scriptTypeAtPrepare(getAttribute(element, "type"), getLanguageAttribute(element));
}

/// Prepare steps 8-13 for a script element whose type attribute is
/// `type_attr` (null: none) and whose language attribute is `language` (""
/// when absent) - the element's, and a speculative script's (HTML 13.2.8:
/// the speculative HTML parser fetches only what the element would).
pub fn scriptTypeAtPrepare(type_attr: ?[]const u8, language: []const u8) ScriptType {
    // Prepare step 8 distinguishes a missing type from an explicitly empty
    // one: the latter is classic even when language says something else.
    // WebKit ScriptElement::determineScriptType makes the same distinction.
    var language_type: ["text/javascript1.5".len]u8 = undefined;
    // Step 8: the type string is the type attribute's value AS WRITTEN - not
    // stripped. Only step 9 also tries the value stripped of ASCII
    // whitespace, for a JavaScript MIME type; steps 10-12 match the string
    // itself, so `type="module "` is no script at all (WPT
    // html/semantics/scripting-1/the-script-element/module/type.html: Chrome
    // and Safari 6/6 follow the spec; Firefox 3/6 runs it - golden rule 2,
    // the spec and two browsers). The same holds for "importmap" and
    // "speculationrules", and for an SVG script, which prepares through here.
    const type_string: []const u8 = if (type_attr) |value| blk: {
        if (value.len == 0) return .classic;
        break :blk value;
    } else blk: {
        if (language.len == 0) return .classic;
        // Step 8's obsolete language form is exactly "text/" + language;
        // language itself is not stripped. No recognized essence is longer.
        if (language.len > language_type.len - "text/".len) return .null;
        @memcpy(language_type[0.."text/".len], "text/");
        @memcpy(language_type["text/".len..][0..language.len], language);
        break :blk language_type[0 .. "text/".len + language.len];
    };

    // Step 9: If the type string is a JavaScript MIME type essence match,
    // or el has a type attribute whose value with leading and trailing
    // ASCII whitespace stripped is one -> classic.
    if (isJavaScriptMimeType(type_string)) {
        return .classic;
    }
    if (type_attr) |value| {
        if (isJavaScriptMimeType(std.mem.trim(u8, value, " \t\n\r\x0c"))) return .classic;
    }

    // Step 10: If type string is "module" (case-insensitive) -> module
    if (std.ascii.eqlIgnoreCase(type_string, "module")) {
        return .module;
    }

    // Step 11: If type string is "importmap" (case-insensitive) -> importmap
    if (std.ascii.eqlIgnoreCase(type_string, "importmap")) {
        return .importmap;
    }

    // Step 12: If type string is "speculationrules" (case-insensitive) -> speculationrules
    if (std.ascii.eqlIgnoreCase(type_string, "speculationrules")) {
        return .speculationrules;
    }

    // Step 13: Otherwise, no script is executed
    return .null;
}

/// Check if a MIME type is a JavaScript MIME type essence match
/// Spec: https://mimesniff.spec.whatwg.org/#javascript-mime-type
fn isJavaScriptMimeType(mime_type: []const u8) bool {
    // JavaScript MIME type essence matches
    const js_types = [_][]const u8{
        "application/ecmascript",
        "application/javascript",
        "application/x-ecmascript",
        "application/x-javascript",
        "text/ecmascript",
        "text/javascript",
        "text/javascript1.0",
        "text/javascript1.1",
        "text/javascript1.2",
        "text/javascript1.3",
        "text/javascript1.4",
        "text/javascript1.5",
        "text/jscript",
        "text/livescript",
        "text/x-ecmascript",
        "text/x-javascript",
    };

    // An essence match compares the entire string with an essence. Parsing
    // parameters or matching only a prefix would execute unsupported types.
    for (js_types) |js_type| {
        if (std.ascii.eqlIgnoreCase(mime_type, js_type)) return true;
    }

    return false;
}

/// DOM "connected": the element's shadow-including root is a document.
///
/// Spec: https://dom.spec.whatwg.org/#connected
/// Not "has a node document" - every node has one. Reading it that way let
/// "prepare the script element" step 7 go on for a script in a detached tree:
/// the HTML fragment parser prepared each script it converted into its
/// DocumentFragment, which set it running when the fragment was inserted.
fn isConnected(element: *runtime.Instance) bool {
    return interfaces.Node.get_isConnected(element) catch false;
}

/// An element's node document: for a node that is no Document, its
/// ownerDocument (DOM: "return this's node document", null only for a
/// Document).
fn getNodeDocument(node: *runtime.Instance) ?*runtime.Instance {
    return interfaces.Node.get_ownerDocument(node) catch null;
}

/// The document's URL, for the realm `script_element` is in: an inline
/// classic script's resource name - the filename its errors report - and the
/// URL a string timer handler is compiled with.
///
/// The document's recorded URL may still read "about:blank" (or nothing).
/// The URL the document was actually fetched from lives on its realm
/// (`runtime.Context.documentUrl`), put there by `setDocumentUrl` during
/// navigation. (Document's `base_uri` field, which this read first, was
/// written by nothing in the tree - initialised to "" and never assigned.
/// Reading it alone made every relative `src` on a dynamically-inserted
/// script resolve to itself, so the fetch went to a bare path with no origin
/// and failed; an absolute URL in the same position worked, which is what
/// isolated it.)
///
/// Not the document BASE URL: that honours `<base>` (`documentBaseUrlAlloc`).
fn documentUrl(document: ?*runtime.Instance, script_element: *runtime.Instance) []const u8 {
    if (document) |doc| {
        const recorded = document_scripts.urlOf(doc);
        if (recorded.len > 0 and !std.mem.eql(u8, recorded, "about:blank")) {
            return recorded;
        }
    }

    // The URL the element's realm records for its document.
    return script_element.ctx.documentUrl() orelse "";
}

/// The document base URL, as a copy owned by `allocator`, or null when it
/// cannot be copied.
///
/// Spec: https://html.spec.whatwg.org/multipage/urls-and-fetching.html#document-base-url
/// "1. If there is no base element that has an href attribute in the
///  Document, then return the Document's fallback base URL.
///  2. Otherwise, return the frozen base URL of the first base element in the
///  Document that has an href attribute, in tree order."
///
/// `Node.baseURI` is that algorithm. A script's `src` resolves against it
/// (prepare step 33.5), and so does everything an inline script's base URL
/// feeds (step 34.1): an inline module's imports and its import.meta.url, an
/// import map's addresses. Resolving against the document's own URL instead
/// sent a frame's `<base href="../"><script src="resources/x.js">` to the
/// wrong directory (module/dynamic-import/v8-code-cache.html).
///
/// An about:blank or about:srcdoc document's base URL is its fallback base
/// URL's step 1 - its about base URL, the creator's or initiator's document
/// base URL when it was made - which `Node.baseURI` answers
/// (document_lifecycle.aboutFallbackBaseUrl); a document whose creator's base
/// URL was itself about:blank has about:blank, against which a relative URL
/// fails to parse, as it does in Chrome and Firefox. (This used to answer the
/// realm's recorded document URL - "" for such a frame - for any about: base
/// URL, from before `Node.baseURI` read the about base URL; lane frames1,
/// queue 101: Chrome 157/158, Firefox 161 and Safari 27.0.1 give an
/// about:blank or srcdoc frame's inline module its about base URL as
/// import.meta.url, tests/wpt/crane/frames1-module-base-url-about-documents.html.)
///
/// The document's URL only when there is no document or its base URL cannot
/// be read.
fn documentBaseUrlAlloc(allocator: std.mem.Allocator, document: ?*runtime.Instance, script_element: *runtime.Instance) ?[]const u8 {
    if (document) |doc| {
        if (interfaces.Node.get_baseURI(doc)) |base| {
            defer doc.ctx.allocator.free(base);
            if (base.len > 0) return allocator.dupe(u8, base) catch null;
        } else |_| {}
    }
    return allocator.dupe(u8, documentUrl(document, script_element)) catch null;
}

/// "Queue an element task on the DOM manipulation task source given el to fire
/// an event named error at el."
///
/// Spec: https://html.spec.whatwg.org/multipage/scripting.html#prepare-the-script-element
/// (steps 33.1, 33.3 and 33.6)
///
/// Queued, not fired, and the difference is observable: fetch-src/empty.html
/// asserts the event arrives after `appendChild` has returned. Before this the
/// three cases returned without firing anything at all, so a page waiting on
/// the element's error event waited out the harness timeout.
fn queueErrorEventTask(script_element: *runtime.Instance) void {
    const ctx = script_element.ctx;
    if (ctx.getOptionalEventLoop() == null) {
        // No event loop to queue on (a context built for tests): the event is
        // still owed, so fire it now rather than lose it.
        fireErrorEvent(ctx.allocator, script_element);
        return;
    }

    const task = ctx.allocator.create(QueuedElementEvent) catch {
        fireErrorEvent(ctx.allocator, script_element);
        return;
    };
    task.* = .{
        .element = script_element,
        .generation = runtime.SlabAllocator.generationOf(script_element),
        .allocator = ctx.allocator,
    };
    // The queued task keeps its element until it has run or is dropped:
    // WebKit queues this event with queueTaskKeepingObjectAlive(*this,
    // TaskSource::DOMManipulation, ...) (ScriptElement::requestClassicScript
    // and requestModuleScript), Blink's element tasks hold their element. A
    // removed script nothing else names once lost its error event to a
    // collection in between (crane/rc6-script-error-event-gc.html). Refcount
    // step 5d: the shadow-mode GCReachableRef.
    task.hold.take(script_element);
    // An element task names el's relevant global (lane queuetask1): a
    // removed frame's error event is dropped, a cached page's waits.
    dom.element_tasks.queueElementTask(script_element, .dom_manipulation, &runQueuedErrorEvent, task, &dropQueuedErrorEvent) catch dropQueuedErrorEvent(task);
}

/// A queued error event task: its element, held (`hold`) from queueing to
/// the task's end, with its slab generation for the teardown net (a realm's
/// end frees the element whatever the task holds).
const QueuedElementEvent = struct {
    element: *runtime.Instance,
    generation: u64,
    allocator: std.mem.Allocator,
    hold: dom.node_holds.TaskHold = .{},

    fn destroy(self: *QueuedElementEvent) void {
        self.hold.release();
        self.allocator.destroy(self);
    }
};

/// `Task.drop`: the loop let the task go unrun.
fn dropQueuedErrorEvent(data: ?*anyopaque) void {
    const task: *QueuedElementEvent = @ptrCast(@alignCast(data orelse return));
    task.destroy();
}

fn runQueuedErrorEvent(data: ?*anyopaque) void {
    const task: *QueuedElementEvent = @ptrCast(@alignCast(data orelse return));
    // The hold ends after the event: the running task is its holder.
    defer task.destroy();

    // The teardown net: the element went with its realm, or its slot was
    // reissued - nobody is left to hear it.
    if (runtime.SlabAllocator.generationOf(task.element) != task.generation) return;

    // An element task: it runs in the element's realm. An error means the
    // realm is gone, and nobody is left to hear the event.
    engine.runTaskInRealm(task.element.ctx, errorEventSteps, task) catch return;
}

fn errorEventSteps(data: ?*anyopaque) void {
    const task: *QueuedElementEvent = @ptrCast(@alignCast(data.?));
    fireErrorEvent(task.allocator, task.element);
}

/// Trusted Types 3.6 "Prepare the script text", then "prepare the script
/// element" step 6's source text: `script`'s script text, OWNED by
/// `allocator`. Null when the algorithm threw (the default policy threw, or
/// the sink type mismatch was blocked): "If that algorithm threw an error,
/// then return" - the error goes no further than prepare.
///
/// The child text content it compares is the CHILDREN's, not the
/// descendants' (dom.script_elements.childTextContent): a script element can
/// have element children - an SVG script the parser nests inside another
/// (execution-timing/138-143), or anything script appends - and their text is
/// not the script's source; walking into them fed the outer script the inner
/// one's text and turned it into a SyntaxError. A CDATASection is a Text
/// node, so its data counts.
fn prepareTheScriptText(allocator: std.mem.Allocator, script: *runtime.Instance, sink: []const u8) !?[]u8 {
    const child_text = try dom.script_elements.childTextContent(allocator, script);
    defer allocator.free(child_text);
    // An element with no slot (not reached through the hook) keeps the
    // pre-Trusted-Types behaviour: its child text content is its source.
    const slot = dom.script_elements.scriptTextOf(script) orelse return try allocator.dupe(u8, child_text);
    // 1. The sink: "HTMLScriptElement text" or "SVGScriptElement text".
    // 2. "If script's script text value is not equal to its child text
    // content, set script's script text to the result of executing get
    // Trusted Type compliant string" with TrustedScript (the spec's
    // TrustedScriptURL is a typo: the default policy is asked for a
    // createScript value, and Blink and Gecko ask for TrustedScript), the
    // script's Document's relevant global object, the child text content,
    // the sink and 'script'.
    if (!std.mem.eql(u8, slot.get(), child_text)) {
        const document = getNodeDocument(script) orelse return null;
        const global = dom.trusted_types.relevantGlobalOf(document) orelse return null;
        // Where the sink requires no Trusted Type, get Trusted Type compliant
        // string returns its input (3.4 steps 2-3): no script runs for it.
        if (!dom.trusted_types.doesSinkTypeRequireTrustedTypes(global, dom.trusted_types.script_sink_group, true)) {
            try slot.set(script.ctx.allocator, child_text);
            return try allocator.dupe(u8, child_text);
        }
        var compliant: CompliantText = .{ .allocator = allocator, .global = global, .input = child_text, .sink = sink };
        // "If the algorithm threw an error, rethrow the error" - to prepare,
        // which returns: an exception the default policy threw is caught here
        // and goes no further.
        if (script.ctx.hasEngine()) {
            const thrown = engine.completionOf(script.ctx, CompliantText.run, &compliant) catch return null;
            if (thrown) |exception| {
                exception.release();
                return null;
            }
        } else {
            CompliantText.run(&compliant) catch return null;
        }
        const value = compliant.result orelse return null;
        defer allocator.free(value);
        try slot.set(script.ctx.allocator, value);
    }
    // "prepare the script element" step 6: the script text.
    return try allocator.dupe(u8, slot.get());
}

/// "Get Trusted Type compliant string" for "prepare the script text", as
/// steps engine.completionOf runs.
const CompliantText = struct {
    allocator: std.mem.Allocator,
    global: *runtime.Instance,
    input: []const u8,
    sink: []const u8,
    result: ?[]u8 = null,

    fn run(data: ?*anyopaque) engine.Error!void {
        const self: *CompliantText = @ptrCast(@alignCast(data.?));
        self.result = dom.trusted_types.getCompliantString(
            self.allocator,
            .script,
            self.global,
            .{ .string = self.input },
            self.sink,
            dom.trusted_types.script_sink_group,
        ) catch |err| return switch (err) {
            error.OutOfMemory => error.OutOfMemory,
            error.ExceptionPending => error.ExceptionPending,
            else => error.TypeError,
        };
    }
};

// =============================================================================
// External Script Loading
// =============================================================================

/// Result of fetching an external script. Every non-null slice is owned by
/// the allocator the fetch was given; `deinit` releases them all.
const ExternalScriptFetchResult = struct {
    body: ?[]const u8,
    content_type: ?[]const u8,
    status: u16,
    /// "fetch a classic script" step 5.5: "Let mutedErrors be true if response
    /// was CORS-cross-origin, and false otherwise" - its type is "opaque" or
    /// "opaqueredirect".
    muted: bool = false,
    /// The response's URL - the last URL in its URL list, i.e. after
    /// redirects. Null when the response carried none.
    final_url: ?[]const u8,

    pub fn deinit(self: *ExternalScriptFetchResult, allocator: std.mem.Allocator) void {
        if (self.body) |b| allocator.free(b);
        if (self.content_type) |ct| allocator.free(ct);
        if (self.final_url) |u| allocator.free(u);
        self.body = null;
        self.content_type = null;
        self.final_url = null;
    }
};

/// Resolve a URL relative to a base URL
/// For now, this is a simple implementation that handles absolute URLs
/// and simple relative paths
fn resolveUrl(allocator: std.mem.Allocator, url: []const u8, base_url: []const u8) ![]const u8 {
    // If URL starts with a scheme, it's absolute
    // Check for "://" (http, https, etc.) or single-colon schemes (javascript:, data:, blob:, etc.)
    if (std.mem.indexOf(u8, url, "://") != null) {
        return url; // Return the original slice, don't allocate
    }

    // Check for single-colon schemes like javascript:, data:, blob:, mailto:, tel:, etc.
    // These are absolute URLs that should not be resolved relative to base
    if (std.mem.indexOf(u8, url, ":")) |colon_pos| {
        // Only treat as absolute if the scheme part contains only valid scheme characters (letters, digits, +, -, .)
        // and the colon is not at position 0
        if (colon_pos > 0) {
            const potential_scheme = url[0..colon_pos];
            var is_valid_scheme = true;
            for (potential_scheme) |c| {
                if (!std.ascii.isAlphanumeric(c) and c != '+' and c != '-' and c != '.') {
                    is_valid_scheme = false;
                    break;
                }
            }
            if (is_valid_scheme and std.ascii.isAlphabetic(potential_scheme[0])) {
                return url; // It's an absolute URL with a single-colon scheme
            }
        }
    }

    // If URL starts with //, it's protocol-relative
    if (std.mem.startsWith(u8, url, "//")) {
        // Extract scheme from base URL
        if (std.mem.indexOf(u8, base_url, "://")) |scheme_end| {
            const scheme = base_url[0..scheme_end];
            const result = try allocator.alloc(u8, scheme.len + 1 + url.len);
            @memcpy(result[0..scheme.len], scheme);
            result[scheme.len] = ':';
            @memcpy(result[scheme.len + 1 ..], url);
            return result;
        }
        // Fallback to https
        const result = try allocator.alloc(u8, 6 + url.len);
        @memcpy(result[0..6], "https:");
        @memcpy(result[6..], url);
        return result;
    }

    // Relative URL - resolve against base
    if (base_url.len == 0) {
        return url; // Can't resolve without base
    }

    // Find the base path (everything up to and including the last /)
    var base_path_end: usize = 0;
    if (std.mem.lastIndexOf(u8, base_url, "/")) |last_slash| {
        base_path_end = last_slash + 1;
    }

    // If URL starts with /, it's root-relative
    if (std.mem.startsWith(u8, url, "/")) {
        // Find the origin (scheme + authority)
        if (std.mem.indexOf(u8, base_url, "://")) |scheme_end| {
            const after_scheme = scheme_end + 3; // Skip "://"
            const origin_end = if (std.mem.indexOfPos(u8, base_url, after_scheme, "/")) |slash|
                slash
            else
                base_url.len;

            const result = try allocator.alloc(u8, origin_end + url.len);
            @memcpy(result[0..origin_end], base_url[0..origin_end]);
            @memcpy(result[origin_end..], url);
            return result;
        }
        return url;
    }

    // Regular relative URL - append to base path
    const result = try allocator.alloc(u8, base_path_end + url.len);
    @memcpy(result[0..base_path_end], base_url[0..base_path_end]);
    @memcpy(result[base_path_end..], url);
    return result;
}

/// HTML "set up the classic script request" given `request` and the script
/// fetch options of `element` (HTML "prepare the script element" step 26-31):
/// its cryptographic nonce (the element's private [[CryptographicNonce]]),
/// integrity metadata (the integrity attribute),
/// parser metadata ("parser-inserted" for a parser-inserted script) and
/// referrer policy (the referrerpolicy attribute). Main fetch step 7 checks
/// the request against the client's CSP list with them (a nonce or a listed
/// hash lets it through).
fn setUpScriptRequest(request: *fetch.internal.InternalRequest, element: *runtime.Instance) !void {
    // Only a nonceable element's nonce (dom.csp_violations.nonceableScriptNonce
    // says why: the browsers apply CSP 6.7.3.1 to an external script too).
    const nonce = dom.csp_violations.nonceableScriptNonce(element, getNonceAttribute(element));
    if (nonce.len > 0) try request.setCryptographicNonceMetadata(nonce);
    try request.setIntegrityMetadata(getAttribute(element, "integrity") orelse "");
    const state = script_element_state.of(element);
    // Step 32: "Let parser metadata be "parser-inserted" if el is
    // parser-inserted, and "not-parser-inserted" otherwise" - for an SVG
    // script too, which is HTML's (SVG 2 15.2) and keeps its own flag
    // (prepareSvgScriptElement step 14). CSP 3 6.7.1.1 step 1.3.1: under
    // 'strict-dynamic' "If the request's parser metadata is
    // "parser-inserted", return "Blocked"" - read from the HTML state alone,
    // a parsed or document.write()n SVG <script href> was fetched as
    // not-parser-inserted and ran (svg/struct/scripted/use-script-not-
    // executed.html, crane/useclone1-svg-script-strict-dynamic.html; Chrome,
    // Firefox and Safari block it). Ruling useclone1-6.
    const parser_inserted = if (state) |s| s.parser_document != null else if (svgScriptState(element)) |flags| flags.parser_inserted else false;
    request.parser_metadata = if (parser_inserted) .parser_inserted else .not_parser_inserted;
    request.render_blocking = if (state) |s| s.fetch_render_blocking else false;
    request.referrer_policy = fetch.internal.policy_container.referrerPolicyFromAttribute(getAttribute(element, "referrerpolicy"));
    // "... and its priority to options's fetch priority": prepare step 31's
    // "the current state of el's fetchpriority content attribute".
    request.priority = script_request.fetchPriorityFromAttribute(getAttribute(element, "fetchpriority"));
}

/// HTML "prepare the script element" step 25.
fn scriptCredentialsMode(element: *runtime.Instance) fetch.internal.CredentialsMode {
    // Prepare step 25: No CORS and Anonymous both give "same-origin" for
    // module fetches, including a classic script's later imports.
    return if (script_request.corsSettingFromAttribute(getAttribute(element, "crossorigin")) == .use_credentials) .include else .same_origin;
}

/// Prepare steps 26-31, with the credentials mode captured at preparation.
fn scriptFetchOptions(element: *runtime.Instance, credentials_mode: fetch.internal.CredentialsMode) module_script.FetchOptions {
    const state = script_element_state.of(element);
    return .{
        // A nonceable element's nonce only (setUpScriptRequest).
        .nonce = dom.csp_violations.nonceableScriptNonce(element, getNonceAttribute(element)),
        .credentials_mode = credentials_mode,
        .integrity = getAttribute(element, "integrity") orelse "",
        .parser_inserted = state != null and state.?.parser_document != null,
        .render_blocking = if (state) |s| s.fetch_render_blocking else false,
        .referrer_policy = fetch.internal.policy_container.referrerPolicyFromAttribute(getAttribute(element, "referrerpolicy")),
    };
}

/// Prepare step 23: an encoding label from charset, or the node document's
/// encoding. The table entry has static lifetime; retaining it needs no owner.
fn classicScriptEncoding(element: *runtime.Instance, document: ?*runtime.Instance) script_encodings.Encoding {
    if (getAttribute(element, "charset")) |label| {
        if (script_encodings.lookup(label)) |encoding| return encoding;
    }
    return documentEncoding(document);
}

fn documentEncoding(document: ?*runtime.Instance) script_encodings.Encoding {
    const doc = document orelse return script_encodings.utf_8;
    var name = interfaces.Document.get_characterSet(doc) catch return script_encodings.utf_8;
    defer name.deinit(doc.ctx.allocator);
    return script_encodings.lookup(name.asSlice()) orelse script_encodings.utf_8;
}

/// Fetch a classic script, processResponseConsumeBody steps 3-5: extract a
/// MIME type, legacy-extract its encoding (ignoring the MIME essence), then
/// Encoding "decode", whose BOM takes precedence. The returned UTF-8 is owned.
/// WebKit ScriptElement::requestClassicScript likewise captures charset at
/// preparation and hands it to its script resource's text decoder.
pub fn decodeClassicScript(allocator: std.mem.Allocator, bytes: []const u8, headers: *const fetch.internal.HeaderList, fallback: script_encodings.Encoding) ![]u8 {
    var encoding = fallback;
    if (try fetch.internal.mime.extractMimeType(allocator, headers)) |mime_value| {
        var mime = mime_value;
        defer mime.deinit();
        if (fetch.internal.mime.parameterIndex(mime, "charset")) |index| {
            const wide = mime.parameters.entries.items()[index].value;
            const label = try allocator.alloc(u8, wide.len);
            defer allocator.free(label);
            // Encoding labels are ASCII. A non-ASCII label is unknown and
            // therefore uses the fallback (legacy-extract step 4).
            const ascii = for (wide, label) |unit, *byte| {
                if (unit > 0x7f) break false;
                byte.* = @intCast(unit);
            } else true;
            if (ascii) encoding = script_encodings.lookup(label) orelse fallback;
        }
    }
    return script_encodings.decode(allocator, bytes, encoding);
}

/// HTML "fetch a classic script" for `element`, synchronously: Crane's
/// fetch completes before this returns, so onComplete's result is the
/// return value.
///
/// Spec: https://html.spec.whatwg.org/multipage/webappapis.html#fetch-a-classic-script
///
/// `body` is null exactly when "fetch a classic script" would hand its
/// onComplete null: a network error or a status that is not an ok status. An
/// ok response with an EMPTY body is a script - one that does nothing - and it
/// still runs and still earns its element a load event, so it comes back as an
/// empty owned slice rather than null.
///
/// Never fails: running out of memory is reported the way the spec reports any
/// other failed fetch, with a null body.
///
fn fetchClassicScript(allocator: std.mem.Allocator, element: *runtime.Instance, document: ?*runtime.Instance, url: []const u8, encoding: script_encodings.Encoding) ExternalScriptFetchResult {
    var result = ExternalScriptFetchResult{
        .body = null,
        .content_type = null,
        .status = 0,
        .final_url = null,
    };

    // Step 1: "Let request be the result of creating a potential-CORS request
    // given url, "script", and CORS setting."
    const request = fetch.internal.InternalRequest.init(allocator, url) catch return result;
    defer request.deinit();
    script_request.createPotentialCorsRequest(request, .script, script_request.corsSettingFromAttribute(getAttribute(element, "crossorigin")));
    // Step 4: "Set up the classic script request given request and options."
    setUpScriptRequest(request, element) catch return result;
    // Step 2: "Set request's client to settings object" - the element's node
    // document's relevant settings object: Fetch reads what "populate request
    // from client" puts on the request.
    if (document) |doc| script_request.populateRequestFromClient(request, doc.ctx) catch return result;
    // Step 3: "Set request's initiator type to "script"."
    request.initiator_type = .script;
    // whatwg/html#12914 (with whatwg/fetch#1755): "set request's no-cors
    // JavaScript fallback encoding to encoding" - what the
    // opaque-response-safelist check decodes a body with that names none
    // (fetch.algorithms.orb, step 15), as the script itself is decoded.
    request.no_cors_javascript_fallback_encoding = encoding;
    script_request.setClassicScriptPriority(request, hasAsyncAttribute(element) or hasDeferAttribute(element));

    // Step 5: "Fetch request". A network error - a transport failure, a CORS
    // failure, or main fetch step 19's MIME type / nosniff blocking, which
    // keys on destination "script" - comes back in-band, as a response of
    // type "error".
    var fetched = fetch.algorithms.fetch(allocator, request, .{}) catch |err| {
        log.debug("Fetch error for script {s}: {}", .{ url, err });
        return result;
    };
    defer fetched.timing_info.deinit();
    const response = fetched.response;
    defer response.deinit();

    // Step 5.1: "If bodyBytes is null or failure, or response's status is not
    // an ok status, then run onComplete given null".
    if (response.response_type == .@"error") return result;
    result.status = response.status;
    if (response.status < 200 or response.status >= 300) return result;

    // Step 5.5.
    result.muted = response.response_type == .@"opaque" or response.response_type == .opaqueredirect;

    if (response.header_list.getFirstValue("content-type")) |ct| {
        result.content_type = allocator.dupe(u8, ct) catch null;
    }
    if (response.url()) |response_url| {
        result.final_url = allocator.dupe(u8, response_url) catch {
            result.deinit(allocator);
            return result;
        };
    }

    const bytes: []const u8 = if (response.body) |resp_body| resp_body.data.items else "";
    result.body = decodeClassicScript(allocator, bytes, &response.header_list, encoding) catch {
        result.deinit(allocator);
        return .{ .body = null, .content_type = null, .status = response.status, .final_url = null };
    };
    return result;
}

/// "Fetch a classic script" onComplete for `element`: "mark as ready el
/// given result", as far as the result - a classic script of `body` (kept by
/// the element, which the result points into), or null for no body (a
/// network error, a status that is not ok) or a script CSP blocked.
fn setClassicScriptResult(element: *runtime.Instance, allowed: bool, body: ?[]const u8, url: []const u8, muted: bool, credentials_mode: fetch.internal.CredentialsMode) ScriptExecutionError!void {
    const state = script_element_state.of(element) orelse return;
    if (!allowed) {
        state.result = .null;
        return;
    }
    if (body) |source| state.cacheSourceText(source) catch return ScriptExecutionError.OutOfMemory;
    if (state.cached_source_text) |kept| {
        var script = ClassicScript.init(kept, url);
        script.muted_errors = muted;
        script.credentials_mode = credentials_mode;
        state.result = .{ .script = script };
    } else {
        // The element still goes through the scheduling: executing it is
        // what fires the error event.
        state.result = .null;
    }
}

// =============================================================================
// "Fetch a classic script" in parallel
// =============================================================================

const AsyncFetch = fetch.algorithms.AsyncFetch;

/// An external classic script's fetch, on the event loop
/// (`fetch.algorithms.AsyncFetch`): HTML "fetch a classic script", whose
/// processResponseConsumeBody runs from the networking task that hands the
/// response over, and whose onComplete marks the element ready there - so a
/// script moved to another document while it loads is not executed ("execute
/// the script element" step 2), and the document it was prepared in waits
/// for it at "the end" step 7 (its as-soon-as-possible queues hold it).
///
/// Held (engine.keepPlatformObjectAlive) from the start until its task has
/// run: nothing else keeps a script-inserted element that script dropped,
/// and its document's queues hold only its address. Every way the fetch can
/// end releases the hold: its task, the task dropped with the loop, the
/// fetch terminated with its realm (`gone`).
///
/// Spec: https://html.spec.whatwg.org/multipage/webappapis.html#fetch-a-classic-script
const ClassicScriptFetch = struct {
    allocator: std.mem.Allocator,
    element: *runtime.Instance,
    element_generation: u64,
    /// The preparation-time document: its queues hold the element.
    document: *runtime.Instance,
    document_generation: u64,
    /// The element's realm: a realm that has ended terminates the fetch.
    realm: runtime.Context,
    /// The element's script URL (BORROWED from the element, which the hold
    /// keeps).
    url: []const u8,
    fetch: ?*AsyncFetch = null,
    /// What `done` found: the body (OWNED) or none, and muted errors.
    body: ?[]u8 = null,
    muted: bool = false,
    credentials_mode: fetch.internal.CredentialsMode = .same_origin,
    /// Prepare step 23's encoding, captured before async fetching. A later
    /// charset edit or adoption cannot change how this response is decoded.
    encoding: script_encodings.Encoding = script_encodings.utf_8,
    /// The task that delivers the result is queued.
    task_queued: bool = false,
    /// Marked before any document-abort callback can start new fetches.
    cancel_requested: bool = false,
    /// The element's pending activity and counted reference, from the
    /// fetch's start to its end (refcount step 5d's GCReachableRef; WebKit's
    /// PendingScript holds `Ref<ScriptElement>`).
    hold: dom.node_holds.ReachableHold = .{},
    /// A script-inserted SVG script's fetch (`startSvgScriptFetch`): the
    /// delivery runs the script and fires load, with no HTML script state
    /// (the SVG script has none), and `url` is this fetch's own copy.
    svg: bool = false,
    /// `url`, owned (allocator) - an SVG script's, which no element state keeps.
    owned_url: ?[]u8 = null,
    /// An SVG script's fetch delays its document's load event from its start
    /// to its end, as HTML's force-async script does by being in the "set of
    /// scripts that will execute as soon as possible" ("the end" step 7).
    delays_load: bool = false,

    fn elementIsLive(self: *const ClassicScriptFetch) bool {
        return runtime.SlabAllocator.generationOf(self.element) == self.element_generation;
    }

    fn documentIsLive(self: *const ClassicScriptFetch) bool {
        return runtime.SlabAllocator.generationOf(self.document) == self.document_generation;
    }

    fn client(self: *ClassicScriptFetch) AsyncFetch.Client {
        return .{ .context = self, .done = fetchDone, .alive = fetchAlive, .gone = fetchGone };
    }
};

// Every classic script fetch whose result has not been delivered is on the
// list of its element's realm (runtime.ContextData
// objects(.classic_script_fetches); `ClassicScriptFetch.realm`). It was one
// list per thread, every realm's fetches in it. "Abort a document" walks
// the document's realm's list: an element adopted from another realm before
// it was prepared keeps its fetch on its own realm's list, which that
// realm's end discards, and whose delivery its preparation-time document's
// end refuses.

/// The script fetches of `realm` not yet delivered (BORROWED: one that ends
/// leaves it, so a walk that can end one re-reads it).
fn fetchesIn(realm: runtime.Context) []const *ClassicScriptFetch {
    return @ptrCast(realm.objects(.classic_script_fetches).items);
}

/// Whether `element`'s result is still being fetched.
fn isFetching(element: *runtime.Instance) bool {
    for (fetchesIn(element.ctx)) |f| {
        if (f.element == element and f.elementIsLive()) return true;
    }
    return false;
}

/// Start "fetch a classic script" for `element` at
/// `url`, prepared in `document`. False when it cannot run in parallel - no
/// event loop to hand the response to - and the caller fetches it
/// synchronously instead.
fn startClassicScriptFetch(element: *runtime.Instance, document: *runtime.Instance, url: []const u8, credentials_mode: fetch.internal.CredentialsMode, encoding: script_encodings.Encoding) bool {
    return startScriptFetch(element, document, url, credentials_mode, encoding) != null;
}

/// `startClassicScriptFetch`'s steps; the fetch started, or null.
fn startScriptFetch(element: *runtime.Instance, document: *runtime.Instance, url: []const u8, credentials_mode: fetch.internal.CredentialsMode, encoding: script_encodings.Encoding) ?*ClassicScriptFetch {
    if (element.ctx.getOptionalEventLoop() == null) return null;
    const allocator = element.ctx.allocator;
    const self = allocator.create(ClassicScriptFetch) catch return null;
    self.* = .{
        .allocator = allocator,
        .element = element,
        .element_generation = runtime.SlabAllocator.generationOf(element),
        .document = document,
        .document_generation = runtime.SlabAllocator.generationOf(document),
        .realm = element.ctx,
        .url = url,
        .credentials_mode = credentials_mode,
        .encoding = encoding,
    };
    self.realm.addObject(.classic_script_fetches, self) catch {
        allocator.destroy(self);
        return null;
    };

    // Steps 1-3: a potential-CORS request, its client the element's node
    // document's settings object, initiator type "script" (as
    // `fetchClassicScript`).
    const request = fetch.internal.InternalRequest.init(allocator, url) catch return abandonStart(self);
    script_request.createPotentialCorsRequest(request, .script, script_request.corsSettingFromAttribute(getAttribute(element, "crossorigin")));
    // Step 4: "Set up the classic script request given request and options."
    setUpScriptRequest(request, element) catch {
        request.deinit();
        return abandonStart(self);
    };
    script_request.populateRequestFromClient(request, document.ctx) catch {
        request.deinit();
        return abandonStart(self);
    };
    request.initiator_type = .script;
    // whatwg/html#12914: the check's fallback encoding (`fetchClassicScript`).
    request.no_cors_javascript_fallback_encoding = encoding;
    script_request.setClassicScriptPriority(request, hasAsyncAttribute(element) or hasDeferAttribute(element));
    // The fetch owns the request from here, even when it fails to start.
    self.fetch = AsyncFetch.start(allocator, request, .{}, dom.agent_fetches.of(document.ctx), self.client()) catch
        return abandonStart(self);
    if (dom.instance_bridge.getNodeBase(element)) |base| self.hold.take(element, base);
    return self;
}

/// `startClassicScriptFetch` for a script-inserted external SVG script: the
/// same fetch (SVG 2 15.2: "a script element is equivalent to the script
/// element in HTML"), owning its URL, delaying its document's load event, and
/// delivering to `svgFetchedSteps`. False when it cannot run in parallel.
fn startSvgScriptFetch(element: *runtime.Instance, document: *runtime.Instance, url: []const u8, credentials_mode: fetch.internal.CredentialsMode, encoding: script_encodings.Encoding) bool {
    if (element.ctx.getOptionalEventLoop() == null) return false;
    const allocator = element.ctx.allocator;
    const owned_url = allocator.dupe(u8, url) catch return false;
    const self = startScriptFetch(element, document, owned_url, credentials_mode, encoding) orelse {
        allocator.free(owned_url);
        return false;
    };
    self.svg = true;
    self.owned_url = owned_url;
    self.delays_load = true;
    dom.document_lifecycle.delayLoadEvent(document);
    return true;
}

fn abandonStart(self: *ClassicScriptFetch) ?*ClassicScriptFetch {
    forgetFetch(self);
    self.allocator.destroy(self);
    return null;
}

fn forgetFetch(self: *ClassicScriptFetch) void {
    self.realm.forgetObject(.classic_script_fetches, self);
}

fn fetchAlive(context: *anyopaque) bool {
    const self: *ClassicScriptFetch = @ptrCast(@alignCast(context));
    return !self.cancel_requested and self.realm.engine_ctx != null;
}

/// The element's realm ended with the fetch in flight, and the fetch was
/// terminated: nothing is delivered. (A fetch whose task is queued is left
/// to the task, or to the task's drop.)
fn fetchGone(context: *anyopaque) void {
    const self: *ClassicScriptFetch = @ptrCast(@alignCast(context));
    self.fetch = null;
    if (self.task_queued) return;
    finishFetch(self, .teardown);
}

/// The response, body and all (from the event loop's network step): step 5,
/// processResponseConsumeBody - keep what onComplete needs, and queue the
/// task that delivers it.
fn fetchDone(context: *anyopaque, outcome: fetch.algorithms.FetchError!fetch.algorithms.FetchResult) void {
    const self: *ClassicScriptFetch = @ptrCast(@alignCast(context));
    dom.reporting.reportScriptFetch(self.realm, self.fetch, outcome);
    self.fetch = null;
    if (outcome) |result_value| {
        var result = result_value;
        defer result.deinit();
        const response = result.response;
        // Step 5.1: "If bodyBytes is null or failure, or response's status
        // is not an ok status, then run onComplete given null" - the
        // response's own status, as `fetchClassicScript` reads it.
        if (response.response_type != .@"error" and response.status >= 200 and response.status < 300) {
            const bytes: []const u8 = if (response.body) |b| b.getBytes() else "";
            self.body = decodeClassicScript(self.allocator, bytes, &response.header_list, self.encoding) catch null;
            // Step 5.5: muted errors for a CORS-cross-origin response.
            self.muted = response.response_type == .@"opaque" or response.response_type == .opaqueredirect;
            // Fetch-classic step 5.6: the result's base URL is the response's.
            // Reuse the element's existing URL owner; the fetch borrows it.
            if (self.svg) {
                // An SVG script's result URL is the response's (fetch-classic
                // step 5.6), kept in its own copy.
                if (response.url()) |final_url| {
                    if (!std.mem.eql(u8, final_url, self.url)) {
                        if (self.allocator.dupe(u8, final_url)) |copy| {
                            if (self.owned_url) |old| self.allocator.free(old);
                            self.owned_url = copy;
                            self.url = copy;
                        } else |_| {
                            if (self.body) |body| self.allocator.free(body);
                            self.body = null;
                        }
                    }
                }
            } else if (self.elementIsLive()) {
                if (script_element_state.of(self.element)) |state| {
                    if (response.url()) |final_url| {
                        if (!std.mem.eql(u8, final_url, self.url)) {
                            self.url = state.setScriptUrl(final_url) catch blk: {
                                // A result whose response URL cannot be retained
                                // is a failed fetch, like a body allocation failure.
                                if (self.body) |body| self.allocator.free(body);
                                self.body = null;
                                break :blk self.url;
                            };
                        }
                    }
                }
            }
        }
    } else |_| {}

    if (!self.elementIsLive() or self.element.ctx.getOptionalEventLoop() == null) return finishFetch(self, .teardown);
    self.task_queued = true;
    // processResponseConsumeBody runs in a fetch task: a global task on the
    // networking task source given the fetch client's global - el's node
    // document's relevant global, which is el's (lane queuetask1).
    dom.element_tasks.queueElementTask(self.element, .networking, &runFetchedTask, self, &dropFetchedTask) catch dropFetchedTask(self);
}

/// The networking task: onComplete - "mark as ready el given result".
fn runFetchedTask(data: ?*anyopaque) void {
    const self: *ClassicScriptFetch = @ptrCast(@alignCast(data orelse return));
    var ending: FetchEnding = .teardown;
    defer finishFetch(self, ending);
    if (self.cancel_requested) return;
    if (!self.elementIsLive() or !self.documentIsLive()) return;
    // A realm retired by a navigation runs none of its tasks.
    if (self.realm.engine_ctx == null) return;
    engine.runTaskInRealm(self.element.ctx, if (self.svg) svgFetchedSteps else fetchedSteps, self) catch return;
    ending = .settled;
}

/// A script-inserted SVG script's fetch has delivered: run it - or, with no
/// body, fire error at it - and fire load, as `runQueuedSvgScript` does.
fn svgFetchedSteps(data: ?*anyopaque) void {
    const self: *ClassicScriptFetch = @ptrCast(@alignCast(data.?));
    forgetFetch(self);
    const allocator = self.element.ctx.allocator;
    const source = self.body orelse return fireErrorEvent(allocator, self.element);
    runSvgScriptSource(self.document, self.element, source, self.url, self.url, true, self.muted, self.credentials_mode);
    // Again after the script: the hold keeps the element through anything
    // the script does, but not through a teardown it starts.
    if (!self.elementIsLive()) return;
    fireLoadEvent(allocator, self.element);
}

fn fetchedSteps(data: ?*anyopaque) void {
    const self: *ClassicScriptFetch = @ptrCast(@alignCast(data.?));
    // No longer fetching: the queues may run it now.
    forgetFetch(self);
    // Out of memory keeping the body: the result is null, as for no body.
    setClassicScriptResult(self.element, true, self.body, self.url, self.muted, self.credentials_mode) catch
        setClassicScriptResult(self.element, false, null, self.url, false, self.credentials_mode) catch {};
    markReadyNow(self.allocator, self.element, self.document);
}

fn prepareAbortFetches(document: *runtime.Instance) bool {
    // Mark every existing queue entry before XHR's abort steps can run
    // script. A listener can enqueue a new script in the same document;
    // clearing all queues afterward would incorrectly cancel that fetch.
    if (document_scripts.of(document)) |lists| {
        if (lists.pending_parsing_blocking_script) |script| markScriptForAbort(script);
        for (lists.scripts_to_execute_asap.items) |script| markScriptForAbort(script);
        for (lists.scripts_to_execute_in_order_asap.items) |script| markScriptForAbort(script);
        for (lists.scripts_to_execute_when_parsing_finished.items) |script| markScriptForAbort(script);
    }
    const generation = runtime.SlabAllocator.generationOf(document);
    var marked = false;
    for (fetchesIn(document.ctx)) |owner| {
        if (owner.document != document or owner.document_generation != generation) continue;
        owner.cancel_requested = true;
        marked = true;
    }
    return marked;
}

fn abortPreparedFetches(document: *runtime.Instance) void {
    const generation = runtime.SlabAllocator.generationOf(document);
    var index: usize = 0;
    while (index < fetchesIn(document.ctx).len) {
        const owner = fetchesIn(document.ctx)[index];
        if (!owner.cancel_requested or owner.document != document or owner.document_generation != generation) {
            index += 1;
            continue;
        }
        cancelFetch(owner);
    }
    const lists = document_scripts.of(document) orelse return;
    if (lists.pending_parsing_blocking_script) |script| {
        if (scriptMarkedForAbort(script)) {
            lists.pending_parsing_blocking_script = null;
            discardScheduledScript(script);
        }
    }
    discardMarkedScriptList(&lists.scripts_to_execute_asap);
    discardMarkedScriptList(&lists.scripts_to_execute_in_order_asap);
    discardMarkedScriptList(&lists.scripts_to_execute_when_parsing_finished);
}

fn markScriptForAbort(script: *runtime.Instance) void {
    if (script_element_state.of(script)) |state| state.discard_on_abort = true;
}

fn scriptMarkedForAbort(script: *runtime.Instance) bool {
    const state = script_element_state.of(script) orelse return false;
    return state.discard_on_abort;
}

fn discardMarkedScriptList(list: *std.ArrayList(*runtime.Instance)) void {
    var index: usize = 0;
    while (index < list.items.len) {
        const script = list.items[index];
        if (!scriptMarkedForAbort(script)) {
            index += 1;
            continue;
        }
        _ = list.orderedRemove(index);
        discardScheduledScript(script);
    }
}

fn discardRealmFetches(realm: runtime.Context) void {
    var index: usize = 0;
    while (index < fetchesIn(realm).len) {
        const owner = fetchesIn(realm)[index];
        if (owner.realm != realm) {
            index += 1;
            continue;
        }
        owner.cancel_requested = true;
        if (owner.documentIsLive()) {
            // Discarding the queues can cancel and destroy this owner. Only
            // compare its address afterward; never dereference it again.
            discardDocumentScripts(owner.document);
            if (index >= fetchesIn(realm).len or fetchesIn(realm)[index] != owner) continue;
        }
        cancelFetch(fetchesIn(realm)[index]);
    }
}

fn cancelFetch(owner: *ClassicScriptFetch) void {
    // A queued task still owns this allocation and pending-activity flag.
    // Suppress delivery now; its callback/drop performs the final release.
    if (owner.task_queued) {
        forgetFetch(owner);
        return;
    }
    finishFetch(owner, .teardown);
}

/// `Task.drop`: the loop is ending with the task still queued.
fn dropFetchedTask(data: ?*anyopaque) void {
    const self: *ClassicScriptFetch = @ptrCast(@alignCast(data orelse return));
    finishFetch(self, .teardown);
}

/// How a script fetch ends, which says whether its document is told.
const FetchEnding = enum { settled, teardown };

fn finishFetch(self: *ClassicScriptFetch, ending: FetchEnding) void {
    // Unlink this owner first: discarding the script cancels any remaining
    // producer, and must not recursively finish this same allocation.
    forgetFetch(self);
    if (self.fetch) |f| {
        self.fetch = null;
        f.terminate();
    }
    // An SVG script has no HTML script state to discard.
    if (ending == .teardown and !self.svg)
        discardUndeliveredScript(self.element, self.element_generation, self.document, self.document_generation);
    self.hold.release();
    if (self.body) |b| self.allocator.free(b);
    if (self.owned_url) |u| self.allocator.free(u);
    const document = self.document;
    const document_live = self.documentIsLive();
    // The load event delay an SVG script's fetch took, given back - unless
    // its document is already gone.
    if (self.delays_load and document_live) dom.document_lifecycle.undelayLoadEvent(document);
    self.allocator.destroy(self);
    // A script that never ran still leaves nothing to wait for once its
    // fetch is over - unless the page itself is going.
    if (ending == .settled and document_live) dom.document_lifecycle.scriptLoadDelayMayHaveEnded(document);
}

// =============================================================================
// Import Map Support (HTML Standard §8.1.6)
// =============================================================================

/// Result of parsing an import map
const ImportMapParseResult = struct {
    /// Imports mapping: bare specifier -> resolved URL
    imports: std.StringHashMap([]const u8),
    integrity: std.StringHashMap([]const u8),

    /// Scopes mapping: scope prefix -> (specifier -> URL)
    scopes: std.StringHashMap(std.StringHashMap([]const u8)),

    /// Error message if parsing failed
    error_message: ?[]const u8,

    /// Allocator used for error message (for cleanup)
    allocator: ?std.mem.Allocator,

    pub fn init(alloc: std.mem.Allocator) ImportMapParseResult {
        return .{
            .imports = std.StringHashMap([]const u8).init(alloc),
            .integrity = std.StringHashMap([]const u8).init(alloc),
            .scopes = std.StringHashMap(std.StringHashMap([]const u8)).init(alloc),
            .error_message = null,
            .allocator = null,
        };
    }

    pub fn deinit(self: *ImportMapParseResult, alloc: std.mem.Allocator) void {
        // Free imports
        var imp_it = self.imports.iterator();
        while (imp_it.next()) |entry| {
            alloc.free(entry.key_ptr.*);
            alloc.free(entry.value_ptr.*);
        }
        self.imports.deinit();

        var integrity_it = self.integrity.iterator();
        while (integrity_it.next()) |entry| {
            alloc.free(entry.key_ptr.*);
            alloc.free(entry.value_ptr.*);
        }
        self.integrity.deinit();

        // Free scopes
        var scope_it = self.scopes.iterator();
        while (scope_it.next()) |entry| {
            alloc.free(entry.key_ptr.*);
            var nested_it = entry.value_ptr.iterator();
            while (nested_it.next()) |nested_entry| {
                alloc.free(nested_entry.key_ptr.*);
                alloc.free(nested_entry.value_ptr.*);
            }
            entry.value_ptr.deinit();
        }
        self.scopes.deinit();
    }
};

/// Normalize a specifier key, steps 1-4. URL-like spellings become serialized
/// absolute URLs; bare names remain names. Empty names are ignored.
/// Design: WebKit JavaScriptCore ImportMap::normalizeSpecifierKey.
fn normalizeSpecifierKey(allocator: std.mem.Allocator, key: []const u8, base_url: []const u8) ?[]const u8 {
    if (key.len == 0) return null;
    const relative = std.mem.startsWith(u8, key, "/") or
        std.mem.startsWith(u8, key, "./") or std.mem.startsWith(u8, key, "../");
    const url = @import("api_parser").encodingParseAndSerialize(
        allocator,
        key,
        if (relative) base_url else null,
        html_core.parser.encoding_sniffing.utf_8,
    ) catch return null;
    return url orelse (allocator.dupe(u8, key) catch return null);
}

fn deinitImportMapEntries(allocator: std.mem.Allocator, map: *std.StringHashMap([]const u8)) void {
    var it = map.iterator();
    while (it.next()) |entry| {
        allocator.free(entry.key_ptr.*);
        allocator.free(entry.value_ptr.*);
    }
    map.deinit();
}

/// Normalize-specifier-map steps 2.1-2.3: keep normalized keys, with the last
/// equivalent spelling replacing the earlier value. All stored strings are owned.
fn normalizeImportMapEntries(allocator: std.mem.Allocator, value: std.json.Value, base_url: []const u8) std.StringHashMap([]const u8) {
    var result = std.StringHashMap([]const u8).init(allocator);
    if (value != .object) return result;
    var it = value.object.iterator();
    while (it.next()) |entry| {
        if (entry.value_ptr.* != .string) continue;
        const key = normalizeSpecifierKey(allocator, entry.key_ptr.*, base_url) orelse continue;
        const target = entry.value_ptr.string;
        const resolved = resolveUrl(allocator, target, base_url) catch {
            allocator.free(key);
            continue;
        };
        const url = if (resolved.ptr != target.ptr) resolved else allocator.dupe(u8, resolved) catch {
            allocator.free(key);
            continue;
        };
        const slot = result.getOrPut(key) catch {
            allocator.free(key);
            allocator.free(url);
            continue;
        };
        if (slot.found_existing) {
            allocator.free(key);
            allocator.free(slot.value_ptr.*);
        }
        slot.value_ptr.* = url;
    }
    return result;
}

/// Parse an import map JSON
/// Spec: https://html.spec.whatwg.org/multipage/webappapis.html#parse-an-import-map-string
fn parseImportMap(
    allocator: std.mem.Allocator,
    json_text: []const u8,
    base_url: []const u8,
) ImportMapParseResult {
    var result = ImportMapParseResult.init(allocator);

    // Parse JSON
    const parsed = std.json.parseFromSlice(std.json.Value, allocator, json_text, .{}) catch {
        result.error_message = allocator.dupe(u8, "Invalid JSON in import map") catch null;
        result.allocator = allocator;
        return result;
    };
    defer parsed.deinit();

    const root = parsed.value;

    // Import map must be an object
    if (root != .object) {
        result.error_message = allocator.dupe(u8, "Import map must be a JSON object") catch null;
        result.allocator = allocator;
        return result;
    }

    const root_obj = root.object;

    // Parse-import-map steps 5-6: normalize URL-like keys before storing
    // them. A later import may supply either the relative spelling or the
    // absolute URL returned by import.meta.resolve().
    if (root_obj.get("imports")) |imports_value| {
        result.imports = normalizeImportMapEntries(allocator, imports_value, base_url);
    }

    if (root_obj.get("scopes")) |scopes_value| {
        if (scopes_value == .object) {
            var scope_it = scopes_value.object.iterator();
            while (scope_it.next()) |entry| {
                if (entry.value_ptr.* != .object) continue;
                // Normalize-scopes step 2.2: parse the scope URL against the
                // base even when its spelling is a bare relative path.
                const scope = (@import("api_parser").encodingParseAndSerialize(
                    allocator,
                    entry.key_ptr.*,
                    base_url,
                    html_core.parser.encoding_sniffing.utf_8,
                ) catch continue) orelse continue;
                var imports = normalizeImportMapEntries(allocator, entry.value_ptr.*, base_url);
                const slot = result.scopes.getOrPut(scope) catch {
                    allocator.free(scope);
                    deinitImportMapEntries(allocator, &imports);
                    continue;
                };
                if (slot.found_existing) {
                    allocator.free(scope);
                    deinitImportMapEntries(allocator, slot.value_ptr);
                }
                slot.value_ptr.* = imports;
            }
        }
    }

    // Parse an import map string step 8; normalize a module integrity map
    // steps 2.1-2.4. Keys are URL-like specifiers, never bare specifiers.
    if (root_obj.get("integrity")) |value| {
        if (value != .object) {
            result.error_message = "Import map integrity must be a JSON object";
            return result;
        }
        var it = value.object.iterator();
        while (it.next()) |entry| {
            if (entry.value_ptr.* != .string) continue;
            const key = entry.key_ptr.*;
            const relative = std.mem.startsWith(u8, key, "/") or
                std.mem.startsWith(u8, key, "./") or std.mem.startsWith(u8, key, "../");
            const resolved = (@import("api_parser").encodingParseAndSerialize(
                allocator,
                key,
                if (relative) base_url else null,
                html_core.parser.encoding_sniffing.utf_8,
            ) catch {
                result.error_message = "Out of memory parsing import-map integrity";
                return result;
            }) orelse continue;
            const metadata = allocator.dupe(u8, entry.value_ptr.string) catch {
                allocator.free(resolved);
                result.error_message = "Out of memory parsing import-map integrity";
                return result;
            };
            const slot = result.integrity.getOrPut(resolved) catch {
                allocator.free(resolved);
                allocator.free(metadata);
                result.error_message = "Out of memory parsing import-map integrity";
                return result;
            };
            if (slot.found_existing) {
                allocator.free(resolved);
                allocator.free(slot.value_ptr.*);
            }
            slot.value_ptr.* = metadata;
        }
    }

    return result;
}

/// Register an import map with the document
/// Spec: https://html.spec.whatwg.org/multipage/webappapis.html#register-an-import-map
fn registerImportMap(
    doc: *runtime.Instance,
    import_map: ImportMapParseResult,
) !void {
    // Merge existing and new import maps step 5: existing URLs keep their
    // integrity; the owning Document's hook enforces that rule.
    var integrity_it = import_map.integrity.iterator();
    while (integrity_it.next()) |entry| {
        try document_modules.addIntegrityMapping(doc, entry.key_ptr.*, entry.value_ptr.*);
    }

    // Register all top-level imports
    var imp_it = import_map.imports.iterator();
    while (imp_it.next()) |entry| {
        try document_modules.addImportMapping(doc, entry.key_ptr.*, entry.value_ptr.*);
    }

    // Register all scoped imports
    var scope_it = import_map.scopes.iterator();
    while (scope_it.next()) |scope_entry| {
        var inner_it = scope_entry.value_ptr.iterator();
        while (inner_it.next()) |inner_entry| {
            try document_modules.addScopedImportMapping(
                doc,
                scope_entry.key_ptr.*,
                inner_entry.key_ptr.*,
                inner_entry.value_ptr.*,
            );
        }
    }
}

// =============================================================================
// Speculation Rules Support (HTML Standard §7.6.1)
// =============================================================================

/// Speculation rule eagerness levels - the Document's prefetch hints keep them
/// Spec: https://html.spec.whatwg.org/multipage/speculative-loading.html#speculation-rule-eagerness
pub const SpeculationEagerness = document_scripts.SpeculationEagerness;

/// A single speculation rule
/// Spec: https://html.spec.whatwg.org/multipage/speculative-loading.html#speculation-rule
pub const SpeculationRule = struct {
    /// URLs to prefetch/prerender (for list-based rules)
    urls: infra.List([]const u8),

    /// Eagerness level
    eagerness: SpeculationEagerness,

    /// Referrer policy override (empty string means use default)
    referrer_policy: []const u8,

    /// Tags for this rule
    tags: infra.List([]const u8),

    /// Whether anonymous client IP is required for cross-origin
    requires_anonymous_client_ip: bool,

    pub fn init(allocator: std.mem.Allocator) SpeculationRule {
        return .{
            .urls = infra.List([]const u8).init(allocator),
            .eagerness = .immediate,
            .referrer_policy = "",
            .tags = infra.List([]const u8).init(allocator),
            .requires_anonymous_client_ip = false,
        };
    }

    pub fn deinit(self: *SpeculationRule, allocator: std.mem.Allocator) void {
        for (0..self.urls.len) |i| {
            if (self.urls.get(i)) |url| {
                allocator.free(url);
            }
        }
        self.urls.deinit();
        for (0..self.tags.len) |i| {
            if (self.tags.get(i)) |tag| {
                allocator.free(tag);
            }
        }
        self.tags.deinit();
        if (self.referrer_policy.len > 0) {
            allocator.free(self.referrer_policy);
        }
    }
};

/// Result of parsing speculation rules
const SpeculationRulesParseResult = struct {
    /// Prefetch rules
    prefetch_rules: infra.List(SpeculationRule),

    /// Prerender rules (treated same as prefetch for now)
    prerender_rules: infra.List(SpeculationRule),

    /// Top-level tag (optional)
    tag: ?[]const u8,

    /// Error message if parsing failed
    error_message: ?[]const u8,

    /// Allocator used for error message (for cleanup)
    allocator: ?std.mem.Allocator,

    pub fn init(alloc: std.mem.Allocator) SpeculationRulesParseResult {
        return .{
            .prefetch_rules = infra.List(SpeculationRule).init(alloc),
            .prerender_rules = infra.List(SpeculationRule).init(alloc),
            .tag = null,
            .error_message = null,
            .allocator = null,
        };
    }

    pub fn deinit(self: *SpeculationRulesParseResult, alloc: std.mem.Allocator) void {
        for (0..self.prefetch_rules.len) |i| {
            if (self.prefetch_rules.get(i)) |*rule| {
                @constCast(rule).deinit(alloc);
            }
        }
        self.prefetch_rules.deinit();
        for (0..self.prerender_rules.len) |i| {
            if (self.prerender_rules.get(i)) |*rule| {
                @constCast(rule).deinit(alloc);
            }
        }
        self.prerender_rules.deinit();
        if (self.tag) |tag| {
            alloc.free(tag);
        }
    }
};

/// Parse speculation rules JSON
/// Spec: https://html.spec.whatwg.org/multipage/speculative-loading.html#parse-a-speculation-rule-set-string
fn parseSpeculationRules(
    allocator: std.mem.Allocator,
    json_text: []const u8,
    base_url: []const u8,
) SpeculationRulesParseResult {
    var result = SpeculationRulesParseResult.init(allocator);

    // Step 1: Parse JSON
    const parsed = std.json.parseFromSlice(std.json.Value, allocator, json_text, .{}) catch {
        result.error_message = allocator.dupe(u8, "Invalid JSON in speculation rules") catch null;
        result.allocator = allocator;
        return result;
    };
    defer parsed.deinit();

    const root = parsed.value;

    // Step 2: Must be an object
    if (root != .object) {
        result.error_message = allocator.dupe(u8, "Speculation rules must be a JSON object") catch null;
        result.allocator = allocator;
        return result;
    }

    const root_obj = root.object;

    // Step 4-5: Get top-level tag if present
    if (root_obj.get("tag")) |tag_value| {
        if (tag_value == .string) {
            result.tag = allocator.dupe(u8, tag_value.string) catch null;
        }
    }

    // Step 7-8: Process "prefetch" and "prerender" arrays
    const rule_types = [_][]const u8{ "prefetch", "prerender" };

    for (rule_types) |rule_type| {
        if (root_obj.get(rule_type)) |rules_value| {
            if (rules_value == .array) {
                for (rules_value.array.items) |rule_value| {
                    const rule = parseSpeculationRule(allocator, rule_value, result.tag, base_url) orelse continue;
                    if (std.mem.eql(u8, rule_type, "prefetch")) {
                        result.prefetch_rules.append(rule) catch continue;
                    } else {
                        result.prerender_rules.append(rule) catch continue;
                    }
                }
            }
        }
    }

    return result;
}

/// Parse a single speculation rule
/// Spec: https://html.spec.whatwg.org/multipage/speculative-loading.html#parse-a-speculation-rule
fn parseSpeculationRule(
    allocator: std.mem.Allocator,
    input: std.json.Value,
    ruleset_tag: ?[]const u8,
    base_url: []const u8,
) ?SpeculationRule {
    // Step 1: Must be an object
    if (input != .object) {
        return null;
    }

    const obj = input.object;

    var rule = SpeculationRule.init(allocator);
    errdefer rule.deinit(allocator);

    // Step 3-7: Determine source (list or document)
    var source: ?[]const u8 = null;
    if (obj.get("source")) |source_value| {
        if (source_value == .string) {
            source = source_value.string;
        }
    }

    // Infer source if not provided
    if (source == null) {
        if (obj.get("urls") != null and obj.get("where") == null) {
            source = "list";
        } else if (obj.get("where") != null and obj.get("urls") == null) {
            source = "document";
        }
    }

    // Step 8-10: Parse URLs for list-based rules
    if (source != null and std.mem.eql(u8, source.?, "list")) {
        if (obj.get("urls")) |urls_value| {
            if (urls_value == .array) {
                for (urls_value.array.items) |url_value| {
                    if (url_value == .string) {
                        // Resolve URL relative to base
                        const resolved = resolveUrl(allocator, url_value.string, base_url) catch continue;
                        const owned_url = if (resolved.ptr != url_value.string.ptr)
                            resolved
                        else
                            allocator.dupe(u8, resolved) catch continue;

                        // Validate it's HTTP(S)
                        if (std.mem.startsWith(u8, owned_url, "http://") or
                            std.mem.startsWith(u8, owned_url, "https://"))
                        {
                            rule.urls.append(owned_url) catch {
                                allocator.free(owned_url);
                                continue;
                            };
                        } else {
                            allocator.free(owned_url);
                        }
                    }
                }
            }
        }
    }

    // Step 12-13: Parse eagerness
    if (obj.get("eagerness")) |eagerness_value| {
        if (eagerness_value == .string) {
            const eagerness_str = eagerness_value.string;
            if (std.mem.eql(u8, eagerness_str, "immediate")) {
                rule.eagerness = .immediate;
            } else if (std.mem.eql(u8, eagerness_str, "eager")) {
                rule.eagerness = .eager;
            } else if (std.mem.eql(u8, eagerness_str, "moderate")) {
                rule.eagerness = .moderate;
            } else if (std.mem.eql(u8, eagerness_str, "conservative")) {
                rule.eagerness = .conservative;
            } else {
                // Invalid eagerness
                return null;
            }
        }
    } else {
        // Default: immediate for list, conservative for document
        if (source != null and std.mem.eql(u8, source.?, "list")) {
            rule.eagerness = .immediate;
        } else {
            rule.eagerness = .conservative;
        }
    }

    // Step 14-15: Parse referrer policy
    if (obj.get("referrer_policy")) |rp_value| {
        if (rp_value == .string) {
            rule.referrer_policy = allocator.dupe(u8, rp_value.string) catch "";
        }
    }

    // Step 16-20: Parse tags
    if (ruleset_tag) |tag| {
        const owned_tag = allocator.dupe(u8, tag) catch null;
        if (owned_tag) |t| {
            rule.tags.append(t) catch {};
        }
    }
    if (obj.get("tag")) |tag_value| {
        if (tag_value == .string) {
            const owned_tag = allocator.dupe(u8, tag_value.string) catch null;
            if (owned_tag) |t| {
                rule.tags.append(t) catch {};
            }
        }
    }

    // Step 21-22: Parse requirements
    if (obj.get("requires")) |req_value| {
        if (req_value == .array) {
            for (req_value.array.items) |req| {
                if (req == .string) {
                    if (std.mem.eql(u8, req.string, "anonymous-client-ip-when-cross-origin")) {
                        rule.requires_anonymous_client_ip = true;
                    }
                }
            }
        }
    }

    return rule;
}

// toDocumentEagerness removed - SpeculationEagerness is the Document's own (dom.document_scripts)

/// Register speculation rules with the document
/// Spec: https://html.spec.whatwg.org/multipage/speculative-loading.html#consider-speculative-loads
fn registerSpeculationRules(
    doc: *runtime.Instance,
    rules: SpeculationRulesParseResult,
) !void {
    // For now, we just store the prefetch URLs in the document
    // A full implementation would:
    // 1. Add to document's speculation rule sets
    // 2. Consider speculative loads (queue microtask)
    // 3. Match against links in the document for document rules
    // 4. Actually initiate prefetch requests

    // Store prefetch URLs for potential use
    for (0..rules.prefetch_rules.len) |i| {
        const rule = rules.prefetch_rules.get(i) orelse continue;
        for (0..rule.urls.len) |j| {
            const url = rule.urls.get(j) orelse continue;
            // Add to document's prefetch hints
            // Convert local eagerness type to Document's eagerness type
            document_scripts.addPrefetchHint(doc, url, rule.eagerness) catch continue;
        }
    }

    // Prerender rules are treated similarly (prefetch for now)
    for (0..rules.prerender_rules.len) |i| {
        const rule = rules.prerender_rules.get(i) orelse continue;
        for (0..rule.urls.len) |j| {
            const url = rule.urls.get(j) orelse continue;
            document_scripts.addPrefetchHint(doc, url, rule.eagerness) catch continue;
        }
    }

    log.debug("Registered {d} prefetch rules and {d} prerender rules\n", .{
        rules.prefetch_rules.len,
        rules.prerender_rules.len,
    });
}

// =============================================================================
// Event Firing for Script Elements
// =============================================================================

/// Fire a load event on a script element
/// Spec: https://html.spec.whatwg.org/multipage/scripting.html#execute-the-script-element (step 8)
///
/// The load event is fired after successful script execution to indicate
/// the script has loaded and executed successfully.
pub fn fireLoadEvent(allocator: std.mem.Allocator, script_element: *runtime.Instance) void {
    // Fire a simple "load" event - not cancelable, doesn't bubble
    fireAtScriptElement(allocator, script_element, "load");
}

/// Fire an event at a script element through the REAL dispatch algorithm:
/// `EventTarget.dispatchEvent`, which walks the event path, invokes listeners
/// and calls the IDL event handler attribute. A script element has a real
/// context, whose entry outlives every Instance created in it. (Events once
/// went through html/event_utils.zig, whose dispatch was a stub that invoked
/// no listener, so neither `script.onload = fn` nor
/// `script.addEventListener("load", fn)` ever ran; that module had no caller
/// left and was deleted, lane flk4.)
///
/// Spec: https://html.spec.whatwg.org/multipage/scripting.html#execute-the-script-element
fn fireAtScriptElement(
    allocator: std.mem.Allocator,
    script_element: *runtime.Instance,
    event_type: []const u8,
) void {
    _ = allocator;
    // Callers include the parser - executeScriptsWhenParsingFinished runs a
    // deferred script and fires its load event from loadHTML, not from script
    // or a task - so the element's realm may not be current. Dispatch wraps
    // the event for its listeners in it (5 CRASHes in one worklist sweep, four
    // of them render-blocking files with a deferred script, when nothing
    // entered it). An error: the realm is gone, and nobody is left to hear the
    // event.
    var fire = ScriptElementEvent{ .element = script_element, .event_type = event_type };
    engine.runInRealm(script_element.ctx, fireAtScriptElementSteps, &fire) catch return;
}

const ScriptElementEvent = struct {
    element: *runtime.Instance,
    event_type: []const u8,
};

fn fireAtScriptElementSteps(data: ?*anyopaque) void {
    const fire: *const ScriptElementEvent = @ptrCast(@alignCast(data.?));
    const event = interfaces.Event.call_constructor(
        fire.element.ctx,
        runtime.DOMString.initInterned(fire.event_type),
        .{ .was_passed = true, .value = .{
            .bubbles = false,
            .cancelable = false,
            .composed = false,
        } },
    ) catch |err| {
        log.debug("Failed to create {s} event: {any}", .{ fire.event_type, err });
        return;
    };
    // Deliberately no `defer deinit`. A listener that runs can hand the event to
    // script, and the engine then holds a wrapper for it; freeing it here would
    // be a use-after-free the moment the handler kept a reference. Nor is it
    // freed with the context: nothing sweeps a context's Instances, and the
    // DebugAllocator reported one leak per external script. So the event is
    // released after dispatch unless something wrapped it.
    const generation = runtime.SlabAllocator.generationOf(event);
    defer event.releaseIfUnwrapped(generation);

    // Fired by the user agent, so trusted (DOM 2.10): dispatchTrusted sets
    // isTrusted.
    _ = @import("dom").fire_event.dispatchTrusted(fire.element, event) catch |err| {
        log.debug("Failed to dispatch {s} event: {any}", .{ fire.event_type, err });
        return;
    };
}

/// Fire an error event on a script element
/// Spec: https://html.spec.whatwg.org/multipage/scripting.html#prepare-the-script-element
///
/// The error event is fired when:
/// - Script source cannot be loaded (network error, 404, etc.)
/// - Script type is not supported
/// - URL parsing fails
/// - CSP blocks the script
///
/// Load-time errors only: an exception a script throws is reported at its
/// global (html/report_exception.zig, "report an exception").
pub fn fireErrorEvent(allocator: std.mem.Allocator, script_element: *runtime.Instance) void {
    // Fire a simple "error" event - not cancelable by default for load errors
    fireAtScriptElement(allocator, script_element, "error");
}

// =============================================================================
// Tests
// =============================================================================

test "resolveUrl - absolute URLs" {
    const allocator = std.testing.allocator;

    // Absolute URLs should be returned as-is (same pointer)
    const abs_url = "https://example.com/script.js";
    const resolved = try resolveUrl(allocator, abs_url, "https://other.com/page.html");
    try std.testing.expectEqual(abs_url.ptr, resolved.ptr);
}

test "resolveUrl - protocol-relative URLs" {
    const allocator = std.testing.allocator;

    const result = try resolveUrl(allocator, "//cdn.example.com/script.js", "https://example.com/page.html");
    defer allocator.free(result);
    try std.testing.expectEqualStrings("https://cdn.example.com/script.js", result);
}

test "resolveUrl - root-relative URLs" {
    const allocator = std.testing.allocator;

    const result = try resolveUrl(allocator, "/scripts/app.js", "https://example.com/path/to/page.html");
    defer allocator.free(result);
    try std.testing.expectEqualStrings("https://example.com/scripts/app.js", result);
}

test "resolveUrl - relative URLs" {
    const allocator = std.testing.allocator;

    const result = try resolveUrl(allocator, "lib.js", "https://example.com/scripts/");
    defer allocator.free(result);
    try std.testing.expectEqualStrings("https://example.com/scripts/lib.js", result);
}

/// `s` repeated `n` times: what `s ** n` was (Zig 0.17 removes `**`; roadmap zig-017).
fn repeatForTest(comptime s: []const u8, comptime n: usize) *const [s.len * n:0]u8 {
    return comptime blk: {
        var out: [s.len * n:0]u8 = undefined;
        for (0..n) |k| @memcpy(out[k * s.len ..][0..s.len], s);
        const final = out;
        break :blk &final;
    };
}

test "isJavaScriptMimeType" {
    try std.testing.expect(isJavaScriptMimeType("text/javascript"));
    try std.testing.expect(isJavaScriptMimeType("TEXT/JAVASCRIPT"));
    try std.testing.expect(!isJavaScriptMimeType("text/javascript; charset=utf-8"));
    try std.testing.expect(isJavaScriptMimeType("application/javascript"));
    try std.testing.expect(isJavaScriptMimeType("application/ecmascript"));

    try std.testing.expect(!isJavaScriptMimeType("text/plain"));
    try std.testing.expect(!isJavaScriptMimeType("application/json"));
    try std.testing.expect(!isJavaScriptMimeType(""));
}

// These cases create platform objects; tests/html links the engine needed by
// their runtime context, while the HTML module's inline tests stay pure Zig.
pub const script_type_test_cases = if (@import("builtin").is_test) struct {
    pub fn attributes() !void {
        interfaces.process_hooks.startHooksForTest();
        const allocator = std.testing.allocator;
        runtime.initializeRuntime(allocator);
        defer runtime.deinitializeRuntime();
        var context = try runtime.ContextData.init(allocator, .{});
        defer context.deinit();

        const Case = struct { type_value: ?[]const u8, language: ?[]const u8, expected: ScriptType };
        const cases = [_]Case{
            .{ .type_value = null, .language = null, .expected = .classic },
            .{ .type_value = "", .language = "unknown", .expected = .classic },
            .{ .type_value = null, .language = "", .expected = .classic },
            .{ .type_value = null, .language = "ECMASCRIPT", .expected = .classic },
            .{ .type_value = null, .language = "javascript1.0", .expected = .classic },
            .{ .type_value = null, .language = "javascript1.5", .expected = .classic },
            .{ .type_value = null, .language = "JSCRIPT", .expected = .classic },
            .{ .type_value = null, .language = "livescript", .expected = .classic },
            .{ .type_value = null, .language = "x-ecmascript", .expected = .classic },
            .{ .type_value = null, .language = "x-javascript", .expected = .classic },
            .{ .type_value = null, .language = " javascript ", .expected = .null },
            .{ .type_value = "text/plain", .language = "javascript", .expected = .null },
            .{ .type_value = "text/javascript; charset=utf-8", .language = "javascript", .expected = .null },
            .{ .type_value = " \tTEXT/JAVASCRIPT\r\n\x0c", .language = "unknown", .expected = .classic },
            .{ .type_value = " ", .language = "javascript", .expected = .null },
            .{ .type_value = "text/javascript\xc2\xa0", .language = null, .expected = .null },
            .{ .type_value = null, .language = repeatForTest("javascript", 20), .expected = .null },
            // Steps 10-12 match the type string as written (step 8: the
            // attribute's value); only step 9's JavaScript MIME type match
            // also tries it stripped (WPT module/type.html; Chrome, Safari).
            .{ .type_value = "module", .language = null, .expected = .module },
            .{ .type_value = "MODULE", .language = null, .expected = .module },
            .{ .type_value = " module", .language = null, .expected = .null },
            .{ .type_value = "module ", .language = null, .expected = .null },
            .{ .type_value = " module ", .language = null, .expected = .null },
            .{ .type_value = "\tmodule\n", .language = null, .expected = .null },
            .{ .type_value = "ImportMap", .language = null, .expected = .importmap },
            .{ .type_value = "importmap ", .language = null, .expected = .null },
            .{ .type_value = " importmap", .language = null, .expected = .null },
            .{ .type_value = "SpeculationRules", .language = null, .expected = .speculationrules },
            .{ .type_value = "speculationrules ", .language = null, .expected = .null },
            .{ .type_value = " speculationrules", .language = null, .expected = .null },
            .{ .type_value = " text/javascript ", .language = null, .expected = .classic },
        };
        for (cases) |case| {
            const element = try HTMLScriptElement.init(allocator, &context);
            defer HTMLScriptElement.deinit(element);
            if (case.type_value) |value| try HTMLScriptElement.set_type(element, runtime.DOMString.initInterned(value));
            if (case.language) |value| try Element.call_setAttribute(element, runtime.DOMString.initInterned("language"), .{ .domstring = runtime.DOMString.initInterned(value) });
            try std.testing.expectEqual(case.expected, determineScriptType(element));
        }
    }
} else struct {};

// =============================================================================
// Import Map Tests
// Spec: https://html.spec.whatwg.org/multipage/webappapis.html#import-maps
// =============================================================================

test "parseImportMap - basic bare specifier mapping" {
    const allocator = std.testing.allocator;

    const json =
        \\{
        \\  "imports": {
        \\    "lodash": "https://cdn.example.com/lodash/v4.17.21/lodash.min.js",
        \\    "react": "https://cdn.example.com/react/v18.2.0/react.min.js"
        \\  }
        \\}
    ;

    var result = parseImportMap(allocator, json, "https://example.com/");
    defer result.deinit(allocator);

    try std.testing.expect(result.error_message == null);
    try std.testing.expectEqual(@as(usize, 2), result.imports.count());
    try std.testing.expectEqualStrings(
        "https://cdn.example.com/lodash/v4.17.21/lodash.min.js",
        result.imports.get("lodash").?,
    );
    try std.testing.expectEqualStrings(
        "https://cdn.example.com/react/v18.2.0/react.min.js",
        result.imports.get("react").?,
    );
}

test "parseImportMap - relative URL resolution" {
    const allocator = std.testing.allocator;

    const json =
        \\{
        \\  "imports": {
        \\    "utils": "lib/utils.js",
        \\    "helpers": "/scripts/helpers.js"
        \\  }
        \\}
    ;

    var result = parseImportMap(allocator, json, "https://example.com/app/");
    defer result.deinit(allocator);

    try std.testing.expect(result.error_message == null);
    try std.testing.expectEqual(@as(usize, 2), result.imports.count());

    // Relative URL should be resolved against base URL
    try std.testing.expectEqualStrings(
        "https://example.com/app/lib/utils.js",
        result.imports.get("utils").?,
    );

    // Root-relative URL
    try std.testing.expectEqualStrings(
        "https://example.com/scripts/helpers.js",
        result.imports.get("helpers").?,
    );
}

test "parseImportMap - scoped imports" {
    const allocator = std.testing.allocator;

    const json =
        \\{
        \\  "imports": {
        \\    "lodash": "https://cdn.example.com/lodash/v4.js"
        \\  },
        \\  "scopes": {
        \\    "/app/": {
        \\      "lodash": "https://cdn.example.com/lodash/v5.js"
        \\    }
        \\  }
        \\}
    ;

    var result = parseImportMap(allocator, json, "https://example.com/");
    defer result.deinit(allocator);

    try std.testing.expect(result.error_message == null);
    try std.testing.expectEqual(@as(usize, 1), result.imports.count());
    try std.testing.expectEqual(@as(usize, 1), result.scopes.count());

    // Top-level import
    try std.testing.expectEqualStrings(
        "https://cdn.example.com/lodash/v4.js",
        result.imports.get("lodash").?,
    );

    // Scoped import - different version for /app/ paths
    const app_scope = result.scopes.get("https://example.com/app/");
    try std.testing.expect(app_scope != null);
    try std.testing.expectEqualStrings(
        "https://cdn.example.com/lodash/v5.js",
        app_scope.?.get("lodash").?,
    );
}

test "parseImportMap - empty imports object" {
    const allocator = std.testing.allocator;

    const json =
        \\{
        \\  "imports": {}
        \\}
    ;

    var result = parseImportMap(allocator, json, "https://example.com/");
    defer result.deinit(allocator);

    try std.testing.expect(result.error_message == null);
    try std.testing.expectEqual(@as(usize, 0), result.imports.count());
}

test "parseImportMap - invalid JSON" {
    const allocator = std.testing.allocator;

    const json = "{ invalid json }";

    const result = parseImportMap(allocator, json, "https://example.com/");
    defer {
        if (result.allocator) |alloc| {
            if (result.error_message) |msg| {
                alloc.free(msg);
            }
        }
    }

    try std.testing.expect(result.error_message != null);
    try std.testing.expectEqualStrings("Invalid JSON in import map", result.error_message.?);
}

test "parseImportMap - non-object root" {
    const allocator = std.testing.allocator;

    const json = "[\"array\", \"not\", \"object\"]";

    const result = parseImportMap(allocator, json, "https://example.com/");
    defer {
        if (result.allocator) |alloc| {
            if (result.error_message) |msg| {
                alloc.free(msg);
            }
        }
    }

    try std.testing.expect(result.error_message != null);
    try std.testing.expectEqualStrings("Import map must be a JSON object", result.error_message.?);
}

test "parseImportMap - package subpath imports" {
    const allocator = std.testing.allocator;

    // Common pattern: package name with trailing slash for subpath imports
    const json =
        \\{
        \\  "imports": {
        \\    "lodash/": "https://cdn.example.com/lodash/",
        \\    "lodash": "https://cdn.example.com/lodash/index.js"
        \\  }
        \\}
    ;

    var result = parseImportMap(allocator, json, "https://example.com/");
    defer result.deinit(allocator);

    try std.testing.expect(result.error_message == null);
    try std.testing.expectEqual(@as(usize, 2), result.imports.count());

    // Base import
    try std.testing.expectEqualStrings(
        "https://cdn.example.com/lodash/index.js",
        result.imports.get("lodash").?,
    );

    // Subpath prefix (trailing slash allows lodash/debounce -> cdn.example.com/lodash/debounce)
    try std.testing.expectEqualStrings(
        "https://cdn.example.com/lodash/",
        result.imports.get("lodash/").?,
    );
}

test "parseImportMap - multiple scopes" {
    const allocator = std.testing.allocator;

    const json =
        \\{
        \\  "imports": {
        \\    "react": "https://cdn.example.com/react/v17.js"
        \\  },
        \\  "scopes": {
        \\    "/new-app/": {
        \\      "react": "https://cdn.example.com/react/v18.js"
        \\    },
        \\    "/legacy/": {
        \\      "react": "https://cdn.example.com/react/v16.js"
        \\    }
        \\  }
        \\}
    ;

    var result = parseImportMap(allocator, json, "https://example.com/");
    defer result.deinit(allocator);

    try std.testing.expect(result.error_message == null);
    try std.testing.expectEqual(@as(usize, 2), result.scopes.count());

    // New app gets React 18
    const new_app_scope = result.scopes.get("https://example.com/new-app/");
    try std.testing.expect(new_app_scope != null);
    try std.testing.expectEqualStrings(
        "https://cdn.example.com/react/v18.js",
        new_app_scope.?.get("react").?,
    );

    // Legacy app gets React 16
    const legacy_scope = result.scopes.get("https://example.com/legacy/");
    try std.testing.expect(legacy_scope != null);
    try std.testing.expectEqualStrings(
        "https://cdn.example.com/react/v16.js",
        legacy_scope.?.get("react").?,
    );
}

test "isUrlLikeSpecifier - URL-like specifiers" {
    // Absolute URLs with schemes
    try std.testing.expect(isUrlLikeSpecifier("https://example.com/module.js"));
    try std.testing.expect(isUrlLikeSpecifier("http://example.com/module.js"));

    // Root-relative
    try std.testing.expect(isUrlLikeSpecifier("/scripts/module.js"));

    // Relative
    try std.testing.expect(isUrlLikeSpecifier("./module.js"));
    try std.testing.expect(isUrlLikeSpecifier("../module.js"));
    try std.testing.expect(isUrlLikeSpecifier("./path/to/module.js"));

    // Bare specifiers (should NOT be URL-like)
    try std.testing.expect(!isUrlLikeSpecifier("lodash"));
    try std.testing.expect(!isUrlLikeSpecifier("react"));
    try std.testing.expect(!isUrlLikeSpecifier("@scoped/package"));
    try std.testing.expect(!isUrlLikeSpecifier("module-name"));
}

// =============================================================================
// Speculation Rules Tests
// Spec: https://html.spec.whatwg.org/multipage/speculative-loading.html
// =============================================================================

test "parseSpeculationRules - basic prefetch rule" {
    const allocator = std.testing.allocator;

    const json =
        \\{
        \\  "prefetch": [
        \\    {
        \\      "source": "list",
        \\      "urls": ["https://example.com/page1", "https://example.com/page2"]
        \\    }
        \\  ]
        \\}
    ;

    const result = parseSpeculationRules(allocator, json, "https://example.com/");
    defer @constCast(&result).deinit(allocator);

    try std.testing.expect(result.error_message == null);
    try std.testing.expectEqual(@as(usize, 1), result.prefetch_rules.len);

    const rule = result.prefetch_rules.get(0).?;
    try std.testing.expectEqual(@as(usize, 2), rule.urls.len);
    try std.testing.expectEqualStrings("https://example.com/page1", rule.urls.get(0).?);
    try std.testing.expectEqualStrings("https://example.com/page2", rule.urls.get(1).?);
    try std.testing.expectEqual(SpeculationEagerness.immediate, rule.eagerness);
}

test "parseSpeculationRules - eagerness levels" {
    const allocator = std.testing.allocator;

    const json =
        \\{
        \\  "prefetch": [
        \\    {
        \\      "urls": ["https://example.com/eager"],
        \\      "eagerness": "eager"
        \\    },
        \\    {
        \\      "urls": ["https://example.com/moderate"],
        \\      "eagerness": "moderate"
        \\    },
        \\    {
        \\      "urls": ["https://example.com/conservative"],
        \\      "eagerness": "conservative"
        \\    }
        \\  ]
        \\}
    ;

    var result = parseSpeculationRules(allocator, json, "https://example.com/");
    defer result.deinit(allocator);

    try std.testing.expect(result.error_message == null);
    try std.testing.expectEqual(@as(usize, 3), result.prefetch_rules.len);
    try std.testing.expectEqual(SpeculationEagerness.eager, result.prefetch_rules.get(0).?.eagerness);
    try std.testing.expectEqual(SpeculationEagerness.moderate, result.prefetch_rules.get(1).?.eagerness);
    try std.testing.expectEqual(SpeculationEagerness.conservative, result.prefetch_rules.get(2).?.eagerness);
}

test "parseSpeculationRules - with tag" {
    const allocator = std.testing.allocator;

    const json =
        \\{
        \\  "tag": "navigation-hints",
        \\  "prefetch": [
        \\    {
        \\      "urls": ["https://example.com/page"],
        \\      "tag": "primary"
        \\    }
        \\  ]
        \\}
    ;

    var result = parseSpeculationRules(allocator, json, "https://example.com/");
    defer result.deinit(allocator);

    try std.testing.expect(result.error_message == null);
    try std.testing.expectEqual(@as(usize, 1), result.prefetch_rules.len);

    // Should have both ruleset tag and rule tag
    try std.testing.expectEqual(@as(usize, 2), result.prefetch_rules.get(0).?.tags.len);
}

test "parseSpeculationRules - invalid JSON" {
    const allocator = std.testing.allocator;

    const json = "{ invalid json }";

    const result = parseSpeculationRules(allocator, json, "https://example.com/");
    defer {
        if (result.allocator) |alloc| {
            if (result.error_message) |msg| {
                alloc.free(msg);
            }
        }
    }

    try std.testing.expect(result.error_message != null);
}

test "parseSpeculationRules - non-HTTP URLs filtered" {
    const allocator = std.testing.allocator;

    const json =
        \\{
        \\  "prefetch": [
        \\    {
        \\      "urls": ["https://example.com/valid", "javascript:alert(1)", "data:text/html,test"]
        \\    }
        \\  ]
        \\}
    ;

    var result = parseSpeculationRules(allocator, json, "https://example.com/");
    defer result.deinit(allocator);

    try std.testing.expect(result.error_message == null);
    try std.testing.expectEqual(@as(usize, 1), result.prefetch_rules.len);
    // Only the HTTPS URL should be kept
    try std.testing.expectEqual(@as(usize, 1), result.prefetch_rules.get(0).?.urls.len);
}

// Task.drop may run synchronously when queueTask cannot allocate. Exercise
// delivery owners without an engine; primitive Owned values still pin the
// independent queue-root contract, and testing.allocator sees task storage.
// Named tests/html tests invoke these private-owner cases. Merely importing
// another module does not collect its test blocks, and refAllDecls would
// needlessly analyze the script execution module's unrelated public API.
pub const delivery_drop_test_cases = if (@import("builtin").is_test) struct {
    const DroppedDeliveryFixture = struct {
        ctx: runtime.ContextData = undefined,
        document: *runtime.Instance = undefined,
        element: *runtime.Instance = undefined,
        drops: usize = 0,

        fn init(self: *@This()) !void {
            interfaces.process_hooks.startHooksForTest();
            runtime.initializeRuntime(std.testing.allocator);
            self.ctx = try runtime.ContextData.init(std.testing.allocator, .{
                .event_loop = .{ .ptr = self, .vtable = &vtable },
            });
            self.document = try interfaces.Document.init(std.testing.allocator, &self.ctx);
            self.element = try interfaces.HTMLScriptElement.init(std.testing.allocator, &self.ctx);
            try dom.document_internals.setContentType(self.document, "text/html");
            try dom.node_document.set(self.element, self.document);
            const state = script_element_state.of(self.element).?;
            state.preparation_time_document = self.document;
            state.preparation_time_document_generation = runtime.SlabAllocator.generationOf(self.document);
            state.delaying_the_load_event = true;
            state.script_type = .module;
            state.execution_root = .{ .root = .{ .value = .undefined }, .element = self.element };
            try dom.document_rendering.block(self.element);
        }

        fn deinit(self: *@This()) void {
            discardDocumentScripts(self.document);
            interfaces.HTMLScriptElement.deinit(self.element);
            interfaces.Document.deinit(self.document);
            self.ctx.deinit();
            runtime.deinitializeRuntime();
        }

        fn expectDiscarded(self: *@This()) !void {
            const state = script_element_state.of(self.element).?;
            const lists = document_scripts.of(self.document).?;
            try std.testing.expect(state.preparation_time_document == null);
            try std.testing.expect(!state.delaying_the_load_event);
            try std.testing.expect(state.execution_root == null);
            try std.testing.expect(!dom.document_rendering.contains(self.document, self.element));
            try std.testing.expect(lists.pending_parsing_blocking_script == null);
            try std.testing.expectEqual(@as(usize, 0), lists.scripts_to_execute_asap.items.len);
            try std.testing.expectEqual(@as(usize, 0), lists.scripts_to_execute_in_order_asap.items.len);
            try std.testing.expectEqual(@as(usize, 0), lists.scripts_to_execute_when_parsing_finished.items.len);
        }

        fn queue(context: *anyopaque, task: runtime.EventLoopTask) void {
            const self: *@This() = @ptrCast(@alignCast(context));
            self.drops += 1;
            if (task.drop) |drop| drop(task.context);
        }
        fn microtask(_: *anyopaque, _: runtime.EventLoopMicrotask) void {}
        fn flush(_: *anyopaque) void {}
        fn once(_: *anyopaque) bool {
            return false;
        }
        fn allocator(_: *anyopaque) std.mem.Allocator {
            return std.testing.allocator;
        }
        const vtable: runtime.EventLoop.VTable = .{
            .queueTask = queue,
            .queueMicrotask = microtask,
            .runMicrotasks = flush,
            .runOnce = once,
            .promiseAllocator = allocator,
        };
    };

    pub fn readyTaskDrop() !void {
        var fixture: DroppedDeliveryFixture = .{};
        try fixture.init();
        defer fixture.deinit();
        _ = try handleScriptSchedulingOf(std.testing.allocator, fixture.element, null, .module, .in_hand);
        try std.testing.expectEqual(@as(usize, 1), fixture.drops);
        try fixture.expectDiscarded();
    }

    pub fn classicDeliveryDrop() !void {
        for (0..4) |kind| {
            var fixture: DroppedDeliveryFixture = .{};
            try fixture.init();
            defer fixture.deinit();
            const lists = document_scripts.of(fixture.document).?;
            switch (kind) {
                0 => try lists.addAsap(fixture.element),
                1 => try lists.appendInOrder(fixture.element),
                2 => try lists.addWhenParsingFinished(fixture.element),
                3 => lists.pending_parsing_blocking_script = fixture.element,
                else => invariant.fail(@src(), "the list kind is 0 to 3"),
            }
            const owner = try std.testing.allocator.create(ClassicScriptFetch);
            owner.* = .{
                .allocator = std.testing.allocator,
                .element = fixture.element,
                .element_generation = runtime.SlabAllocator.generationOf(fixture.element),
                .document = fixture.document,
                .document_generation = runtime.SlabAllocator.generationOf(fixture.document),
                .realm = &fixture.ctx,
                .url = "https://example.test/script.js",
                .task_queued = true,
            };
            try fixture.ctx.addObject(.classic_script_fetches, owner);
            dropFetchedTask(owner);
            try fixture.expectDiscarded();
            try std.testing.expect(!isFetching(fixture.element));
        }
    }

    pub fn initialModuleCancellation() !void {
        var fixture: DroppedDeliveryFixture = .{};
        try fixture.init();
        defer fixture.deinit();
        const owner = try std.testing.allocator.create(ModuleElementGraph);
        owner.* = .{
            .allocator = std.testing.allocator,
            .element = fixture.element,
            .element_generation = runtime.SlabAllocator.generationOf(fixture.element),
            .document = fixture.document,
            .document_generation = runtime.SlabAllocator.generationOf(fixture.document),
            .element_root = .{ .value = .undefined },
            .document_root = .{ .value = .undefined },
        };
        // Graph.dropTask calls gone before loader.start returns on queue OOM.
        ModuleElementGraph.gone(owner);
        try std.testing.expect(!try handleScriptSchedulingOf(std.testing.allocator, fixture.element, null, .module, .fetching));
        try fixture.expectDiscarded();
    }

    pub fn readyTaskAllocationFailure() !void {
        var fixture: DroppedDeliveryFixture = .{};
        try fixture.init();
        defer fixture.deinit();
        try document_scripts.of(fixture.document).?.addAsap(fixture.element);
        var failing = std.testing.FailingAllocator.init(std.testing.allocator, .{ .fail_index = 0 });
        const original_allocator = fixture.ctx.allocator;
        fixture.ctx.allocator = failing.allocator();
        defer fixture.ctx.allocator = original_allocator;
        queueMarkAsReady(fixture.element, fixture.document);
        try std.testing.expectEqual(@as(usize, 0), fixture.drops);
        try fixture.expectDiscarded();
    }

    pub fn generationGuard() !void {
        var fixture: DroppedDeliveryFixture = .{};
        try fixture.init();
        defer fixture.deinit();
        const state = script_element_state.of(fixture.element).?;
        try document_scripts.of(fixture.document).?.addAsap(fixture.element);
        discardUndeliveredScript(fixture.element, runtime.SlabAllocator.generationOf(fixture.element), fixture.document, state.preparation_time_document_generation + 1);
        try std.testing.expect(state.execution_root != null);
        try std.testing.expect(state.delaying_the_load_event);
        try std.testing.expect(dom.document_rendering.contains(fixture.document, fixture.element));
        try std.testing.expectEqual(@as(usize, 1), document_scripts.of(fixture.document).?.scripts_to_execute_asap.items.len);
    }

    /// Exercises the production Graph.dropTask -> cancel -> client.gone path,
    /// including document cleanup re-entering the now-unlinked loader.
    pub fn initialGraphTaskDrop() !void {
        for (0..2) |kind| {
            var fixture: DroppedDeliveryFixture = .{};
            try fixture.init();
            defer fixture.deinit();
            const allocator = std.testing.allocator;
            const Pending = @FieldType(module_script.AsyncModuleLoader, "pending");
            var loader: module_script.AsyncModuleLoader = .{
                .allocator = allocator,
                .env = moduleEnvironment(fixture.element, fixture.document).?,
                .owner = fixture.document,
                .owner_generation = runtime.SlabAllocator.generationOf(fixture.document),
                .pending = Pending.init(allocator),
            };
            defer {
                // This test owns stack loader storage, not Document.
                const internal = dom.document_internals.getInternal(fixture.document).?;
                internal.module_loader = null;
                internal.dispose_module_loader = null;
                loader.discard();
                loader.graphs.deinit(allocator);
                loader.pending.deinit();
            }
            try document_modules.setLoader(fixture.document, &loader, &preserveStackLoader);
            const internal = dom.document_internals.getInternal(fixture.document).?;
            // The second case has a suspended lifecycle, so the graph's drop
            // queues a continuation which queueTask also immediately drops.
            internal.load_waiting_on_delay = kind == 1;
            var inline_script: module_script.ModuleScript = .{
                .allocator = allocator,
                .base_url = "https://example.test/inline.mjs",
            };
            const owner = try allocator.create(ModuleElementGraph);
            owner.* = .{
                .allocator = allocator,
                .element = fixture.element,
                .element_generation = runtime.SlabAllocator.generationOf(fixture.element),
                .document = fixture.document,
                .document_generation = runtime.SlabAllocator.generationOf(fixture.document),
                .element_root = .{ .value = .undefined },
                .document_root = .{ .value = .undefined },
            };
            // A null record supplies an inline graph with no network request
            // or JavaScript engine, but start still queues the real Graph task.
            loader.start(inline_script.base_url, .javascript, &inline_script, .{}, .{
                .context = owner,
                .done = ModuleElementGraph.done,
                .gone = ModuleElementGraph.gone,
                .element = fixture.element,
            }) catch |err| {
                owner.destroy();
                return err;
            };
            try std.testing.expectEqual(@as(usize, 0), loader.graphs.items.len);
            try std.testing.expectEqual(@as(usize, 0), loader.pending.count());
            try fixture.expectDiscarded();
            try std.testing.expectEqual(@as(usize, if (kind == 0) 1 else 2), fixture.drops);
            try std.testing.expect(!try handleScriptSchedulingOf(allocator, fixture.element, null, .module, .fetching));
            try std.testing.expect(!internal.ready_for_post_load_tasks);
            try std.testing.expectEqual(kind == 1, internal.load_waiting_on_delay);
        }
    }

    fn preserveStackLoader(_: *anyopaque) void {}
} else struct {};

test "import map normalizes URL-like keys before exact matching" {
    const allocator = std.testing.allocator;
    var parsed = parseImportMap(allocator,
        \\{"imports":{"./unused/../name":"https://example.test/one.js", "name":"https://example.test/bare.js", "":"https://example.test/ignored.js"},
        \\ "scopes":{"./":{"./name":"https://example.test/scoped.js"}}}
    , "https://example.test/app/page.html");
    defer parsed.deinit(allocator);
    try std.testing.expect(parsed.error_message == null);
    try std.testing.expectEqual(@as(usize, 2), parsed.imports.count());
    try std.testing.expectEqualStrings("https://example.test/one.js", parsed.imports.get("https://example.test/app/name") orelse "missing");
    try std.testing.expectEqualStrings("https://example.test/bare.js", parsed.imports.get("name") orelse "missing");
    const scoped = parsed.scopes.get("https://example.test/app/") orelse return error.MissingScope;
    try std.testing.expectEqualStrings("https://example.test/scoped.js", scoped.get("https://example.test/app/name") orelse "missing");
}

test "normalization collisions replace import-map values without leaking" {
    const allocator = std.testing.allocator;
    var parsed = parseImportMap(allocator,
        \\{"imports":{"./name":"https://example.test/one.js", "https://example.test:443/app/name":"https://example.test/two.js"},
        \\ "scopes":{"/app/":{"old":"https://example.test/old.js"}, "/app/./":{"new":"https://example.test/new.js"}}}
    , "https://example.test/app/page.html");
    defer parsed.deinit(allocator);
    try std.testing.expect(parsed.error_message == null);
    try std.testing.expectEqual(@as(usize, 1), parsed.imports.count());
    try std.testing.expectEqualStrings("https://example.test/two.js", parsed.imports.get("https://example.test/app/name") orelse "missing");
    try std.testing.expectEqual(@as(usize, 1), parsed.scopes.count());
    const scoped = parsed.scopes.get("https://example.test/app/") orelse return error.MissingScope;
    try std.testing.expect(scoped.get("old") == null);
    try std.testing.expectEqualStrings("https://example.test/new.js", scoped.get("new") orelse "missing");
}
