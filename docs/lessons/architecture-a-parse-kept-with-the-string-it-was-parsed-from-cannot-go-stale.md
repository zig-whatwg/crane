# Architecture: A parse kept with the string it was parsed from cannot go stale

**Date**: 2026-12-04
**Lesson**: When a value is derived by parsing a string that several owners can change, keep the parse together with that string and compare the string on each use. This is a cache with no invalidation hooks, so no writer can leave it stale.

**Why**: Blink and WebKit keep the document base URL parsed (Document::base_url_, Document::m_baseURL) and parse it again from every setter that can move it: SetURL, ProcessBaseElement and SetBaseURLOverride call UpdateBaseURL. Crane's document base URL has four owners in different files: the realm's record of the document's URL (navigation, history and fragment navigation write it), the frozen base URL of the first base element, a clone's base URL override, and the about base URL of an about:blank or srcdoc document. If any one of them were missed, the cache would serve a stale base, and a hyperlink's URL would quietly change with it.

**What Happened**: perfmove1's base-vs-base pair read `url.anchor-search-get` at 1.242 when the only difference was a document URL 5 bytes longer (queue 177). Lane small8's untimed look gave the shape: one launch per mode, every document URL length from 40 to 240 characters. a.search grew by 12.4 ns per character, and showModal()+close() was flat. `sample` named the cause in one run. `dom.encoding_parse` read Node.baseURI (two copies), and `api_parser.encodingParseAndSerialize` parsed that base string on every call: 1,111 of the getter's 2,693 samples at 118 characters, 942 of 2,499 at 81.

**Fix**: `InternalState.parsed_base_url` holds the base URL's serialization (owned) and its parse. `encoding_parse.parsedBaseUrl` reads the base through a borrowed single-source helper (`document_internals.documentBaseURL`, which `Node.baseURI` copies), compares it with the key, and parses again only when it differs. A guard test resolves anchors and images against `document.baseURI` read afresh, across pushState, replaceState, a hash change, base insertion, href change and removal, a clone's override, and an about:blank frame.

**Takeaway**: **Key a derived value by its source's bytes when its sources have many writers: one compare per use replaces a hook in every writer, and it is right by construction. Draw the cost curve across lengths in one launch before blaming a length threshold.**
