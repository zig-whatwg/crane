//! Lane md1 (GitHub #465): the HTML engine's Markdown dump of a live
//! document, through the Browser-side entry the CLI and MCP use
//! (browser.page_dump): one realistic page per row of #465's element
//! mapping and per rule of "What is left out", each pinned by its exact
//! output.

const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");
const Browser = browser_mod.Browser;
const page_dump = browser_mod.page_dump;

const base_url = "https://md.test/docs/page.html";

const Page = struct {
    browser: *Browser,

    fn init() !Page {
        const browser = try Browser.init(testing.allocator, .{ .snapshot_path = "" });
        errdefer browser.deinit();
        try browser.navigateWithOptions(base_url, .window, .{ .skip_load = true });
        return .{ .browser = browser };
    }

    fn deinit(self: *Page) void {
        self.browser.deinit();
    }

    fn load(self: *Page, markup: []const u8) !void {
        const context = self.browser.current_context orelse return error.NoContext;
        try context.loadHTML(markup, .{ .base_url = base_url });
    }

    fn dump(self: *Page, request: page_dump.Request) !page_dump.Dump {
        return page_dump.dumpTraversable(self.browser, self.browser.hostTraversableId().?, testing.allocator, request);
    }

    fn expectMarkdown(self: *Page, markup: []const u8, options: page_dump.MarkdownOptions, expected: []const u8) !void {
        try self.load(markup);
        var result = try self.dump(.{ .format = .markdown, .markdown = options });
        defer result.deinit(testing.allocator);
        try testing.expectEqualStrings(expected, result.text);
        try testing.expect(!result.truncated);
    }
};

test "markdown: headings, paragraphs, inline formatting, breaks and rules" {
    var page = try Page.init();
    defer page.deinit();
    try page.expectMarkdown(
        \\<!doctype html><html><head><title>T</title><style>.x{color:red}</style><script>var a = "script text";</script></head>
        \\<body><h1>Main <em>title</em></h1>
        \\<p>Some <strong>bold</strong>, <b>b</b>, <em>em</em>, <i>i</i>, <del>gone</del> and <code>x = 1</code> text.</p>
        \\<p>Line one<br>line two</p>
        \\<hr>
        \\<h2>Sub</h2><p>End.</p></body></html>
    , .{},
        \\# Main *title*
        \\
        \\Some **bold**, **b**, *em*, *i*, ~~gone~~ and `x = 1` text.
        \\
        \\Line one\
        \\line two
        \\
        \\---
        \\
        \\## Sub
        \\
        \\End.
        \\
    );
}

test "markdown: links and images are absolute, tracking stripped, data: and decorative images dropped" {
    var page = try Page.init();
    defer page.deinit();
    try page.expectMarkdown(
        \\<!doctype html><body><p>See <a href="/guide?utm_source=nl&amp;id=7" title="The guide">the guide</a> and <a href="other.html">other</a>.</p>
        \\<p><img src="/img/cat.png" alt="A cat"> <img src="data:image/png;base64,AAAA" alt="inline"> <img src="spacer.gif" alt=""></p>
        \\<p><a href="#">Menu</a> <a href="javascript:void(0)">Run</a></p></body>
    , .{},
        \\See [the guide](https://md.test/guide?id=7 "The guide") and [other](https://md.test/docs/other.html).
        \\
        \\![A cat](https://md.test/img/cat.png) inline
        \\
        \\Menu Run
        \\
    );
}

test "markdown: nested, ordered, reversed and task lists" {
    var page = try Page.init();
    defer page.deinit();
    try page.expectMarkdown(
        \\<!doctype html><body><ul><li>One</li><li>Two<ul><li>Two A</li><li>Two B</li></ul></li><li></li><li>Three</li></ul>
        \\<ol start="3"><li>Third</li><li value="7">Seventh</li><li>Eighth</li></ol>
        \\<ol reversed><li>c</li><li>b</li><li>a</li></ol>
        \\<ul><li><input type="checkbox" checked> Done</li><li><input type="checkbox"> Todo</li></ul></body>
    , .{},
        \\- One
        \\- Two
        \\  - Two A
        \\  - Two B
        \\- Three
        \\
        \\3. Third
        \\7. Seventh
        \\8. Eighth
        \\
        \\3. c
        \\2. b
        \\1. a
        \\
        \\- [x] Done
        \\- [ ] Todo
        \\
    );
}

test "markdown: code blocks with languages from markup, inline code, white-space: pre outside pre" {
    var page = try Page.init();
    defer page.deinit();
    try page.expectMarkdown(
        \\<!doctype html><body><pre><code class="language-js">const a = 1;
        \\if (a) {
        \\  console.log("`x`");
        \\}
        \\</code></pre>
        \\<div class="highlight highlight-source-python"><pre><span class="k">def</span> f():
        \\    <span>return</span> 1</pre></div>
        \\<pre data-lang="Rust">fn main() {}</pre>
        \\<pre class="brush: ts notranslate">let x: number;</pre>
        \\<div class="code-wrap"><div class="code-lang">bash</div><pre>ls -la</pre><button>Copy</button></div>
        \\<p>Inline <code>a`b</code> and <kbd>Ctrl</kbd>+<kbd>C</kbd>.</p>
        \\<div style="white-space: pre">keep   these
        \\lines</div>
        \\</body>
    , .{},
        \\```js
        \\const a = 1;
        \\if (a) {
        \\  console.log("`x`");
        \\}
        \\```
        \\
        \\```python
        \\def f():
        \\    return 1
        \\```
        \\
        \\```rust
        \\fn main() {}
        \\```
        \\
        \\```ts
        \\let x: number;
        \\```
        \\
        \\```bash
        \\ls -la
        \\```
        \\
        \\Inline ``a`b`` and `Ctrl`+`C`.
        \\
        \\keep   these\
        \\lines
        \\
    );
}

test "markdown: data tables become GFM tables; layout tables are unwrapped" {
    var page = try Page.init();
    defer page.deinit();
    try page.expectMarkdown(
        \\<!doctype html><body><table><caption>Prices</caption><thead><tr><th>Item</th><th align="right">Cost</th><th style="text-align: left">Note</th></tr></thead>
        \\<tbody><tr><td>Tea | hot</td><td>$2</td><td>warm</td></tr><tr><td colspan="2">Free refills</td></tr></tbody></table>
        \\<table><tr><td>1</td><td>2</td></tr><tr><td>3</td><td>4</td></tr></table>
        \\<table role="presentation"><tr><td>Left <b>side</b></td><td>Right side</td></tr></table></body>
    , .{},
        \\Prices
        \\
        \\| Item | Cost | Note |
        \\| --- | ---: | :--- |
        \\| Tea \| hot | $2 | warm |
        \\| Free refills |  |  |
        \\
        \\|  |  |
        \\| --- | --- |
        \\| 1 | 2 |
        \\| 3 | 4 |
        \\
        \\Left **side** Right side
        \\
    );
}

test "markdown: quotes, definition lists, details, figures and text-only phrasing" {
    var page = try Page.init();
    defer page.deinit();
    try page.expectMarkdown(
        \\<!doctype html><body><blockquote><p>Quoted <em>text</em>.</p><blockquote><p>Nested</p></blockquote></blockquote>
        \\<dl><dt>Term</dt><dd>Definition here.</dd></dl>
        \\<details><summary>More info</summary><p>Collapsed body.</p></details>
        \\<figure><img src="/f.png" alt="Fig"><figcaption>A figure</figcaption></figure>
        \\<p>He said <q>hello</q> at <time>noon</time> <abbr title="x">ABBR</abbr> x<sup>2</sup>.</p></body>
    , .{},
        \\> Quoted *text*.
        \\>
        \\> > Nested
        \\
        \\**Term**
        \\
        \\Definition here.
        \\
        \\**More info**
        \\
        \\Collapsed body.
        \\
        \\![Fig](https://md.test/f.png)
        \\
        \\*A figure*
        \\
        \\He said "hello" at noon ABBR x2.
        \\
    );
}

test "markdown: what no reader sees is left out - computed-hidden, hidden, inert, aria-hidden, controls, embeds" {
    var page = try Page.init();
    defer page.deinit();
    try page.expectMarkdown(
        \\<!doctype html><head><style>.gone{display:none}.inv{visibility:hidden}</style></head>
        \\<body><p>Visible</p><p class="gone">display none</p><p class="inv">invisible</p><p hidden>hidden attr</p>
        \\<p aria-hidden="true">aria hidden</p><div inert>inert</div><p style="content-visibility:hidden">cv hidden</p>
        \\<script>var s = "script text";</script><noscript>no script</noscript><template><p>tpl</p></template>
        \\<form><label for=n>Name</label><input id=n value="v"><select><option>Opt</option></select><textarea>ta</textarea><button>Go</button></form>
        \\<svg><text>svg text</text></svg><canvas>canvas</canvas><dialog>closed dialog</dialog><dialog open>open dialog</dialog>
        \\<p>End</p></body>
    , .{},
        \\Visible
        \\
        \\open dialog
        \\
        \\End
        \\
    );
}

test "markdown: the flat tree - shadow roots, open and closed, with slotted content and fallback" {
    var page = try Page.init();
    defer page.deinit();
    try page.expectMarkdown(
        \\<!doctype html><body><div id="host"><template shadowrootmode="open"><h2>Shadow title</h2><slot name="a"></slot><p>Shadow body</p><slot>Fallback</slot></template><span slot="a">Slotted A</span><span slot="b">Unassigned</span></div>
        \\<div id="closed"><template shadowrootmode="closed"><p>Closed content</p></template><p>Light hidden</p></div></body>
    , .{},
        \\## Shadow title
        \\
        \\Slotted A
        \\
        \\Shadow body
        \\
        \\Fallback
        \\
        \\Closed content
        \\
    );
}

test "markdown: text is escaped only where CommonMark would read markup; Unicode spaces normalized" {
    var page = try Page.init();
    defer page.deinit();
    try page.expectMarkdown(
        \\<!doctype html><body><p>1. Not a list</p><p># Not a heading</p><p>Use *stars* and _under_ and [brackets] &lt;tags&gt;</p><p>snake_case_name</p>
        \\<p>Non&nbsp;breaking&#8203;zero soft&shy;hyphen</p></body>
    , .{},
        \\1\. Not a list
        \\
        \\\# Not a heading
        \\
        \\Use \*stars\* and \_under\_ and \[brackets] \<tags>
        \\
        \\snake_case_name
        \\
        \\Non breakingzero softhyphen
        \\
    );
}

test "markdown: skip links, heading permalinks and widget links are left out; touching links get a space" {
    var page = try Page.init();
    defer page.deinit();
    try page.expectMarkdown(
        \\<!doctype html><body><a href="#main" class="skip">Skip to main content</a>
        \\<h2 id="intro"><a href="#intro">Introduction</a></h2>
        \\<h2 id="usage">Usage<a class="anchor" href="#usage">&para;</a></h2>
        \\<h3 id="api">API</h3><a href="#api" aria-label="permalink">#</a>
        \\<p>Text. <a href="https://codesandbox.io/s/x">Open in CodeSandbox</a></p>
        \\<div><a href="/start">Get started</a><a href="/demo">Request a demo</a></div>
        \\<div style="display:flex"><span>Price:</span><span>$5</span></div>
        \\<a href="/post"><h3>Post title</h3><p>Summary of the post.</p></a></body>
    , .{},
        \\## Introduction
        \\
        \\## Usage
        \\
        \\### API
        \\
        \\Text.
        \\
        \\[Get started](https://md.test/start) [Request a demo](https://md.test/demo)
        \\
        \\Price: $5
        \\
        \\### [Post title](https://md.test/post)
        \\
        \\Summary of the post.
        \\
    );
}

test "markdown: MathML as TeX or alttext; iframes as links to their source" {
    var page = try Page.init();
    defer page.deinit();
    const markup =
        \\<!doctype html><body><p>Euler: <math><semantics><mrow><mi>e</mi></mrow><annotation encoding="application/x-tex">e^{i\pi}+1=0</annotation></semantics></math> done.</p>
        \\<math display="block" alttext="x squared"><msup><mi>x</mi><mn>2</mn></msup></math>
        \\<iframe src="/embed" title="Embedded map"></iframe><iframe src="about:blank"></iframe><p>After</p></body>
    ;
    try page.expectMarkdown(markup, .{},
        \\Euler: $e^{i\pi}+1=0$ done.
        \\
        \\x squared
        \\
        \\[Embedded map](https://md.test/embed)
        \\
        \\After
        \\
    );
    try page.expectMarkdown(markup, .{ .links = .none },
        \\Euler: $e^{i\pi}+1=0$ done.
        \\
        \\x squared
        \\
        \\After
        \\
    );
}

test "markdown: links as references or none; images as alt or none" {
    var page = try Page.init();
    defer page.deinit();
    const markup =
        \\<!doctype html><body><p><a href="/a">A</a>, <a href="/b" title="Bee">B</a>, <a href="/a">A again</a> <img src="/i.png" alt="I"></p></body>
    ;
    try page.expectMarkdown(markup, .{ .links = .references },
        \\[A][1], [B][2], [A again][1] ![I][3]
        \\
        \\[1]: https://md.test/a
        \\[2]: https://md.test/b "Bee"
        \\[3]: https://md.test/i.png
        \\
    );
    try page.expectMarkdown(markup, .{ .links = .none },
        \\A, B, A again ![I](https://md.test/i.png)
        \\
    );
    try page.expectMarkdown(markup, .{ .images = .alt }, "[A](https://md.test/a), [B](https://md.test/b \"Bee\"), [A again](https://md.test/a) I\n");
    try page.expectMarkdown(markup, .{ .images = .none }, "[A](https://md.test/a), [B](https://md.test/b \"Bee\"), [A again](https://md.test/a)\n");
}

test "markdown: fit mode drops page chrome and keeps the main heading" {
    var page = try Page.init();
    defer page.deinit();
    const markup =
        \\<!doctype html><body><header><a href="/">Site</a><nav><a href="/a">A</a> <a href="/b">B</a></nav></header>
        \\<main><article><header><h1>Article title</h1></header><p>Article body text that is long enough to count as the content of the page here.</p></article>
        \\<aside>Related stuff</aside></main>
        \\<form role="search"><input type="search"></form>
        \\<div role="dialog" aria-modal="true">Cookie consent</div>
        \\<footer>Copyright</footer></body>
    ;
    try page.expectMarkdown(markup, .{},
        \\[Site](https://md.test/)
        \\
        \\[A](https://md.test/a) [B](https://md.test/b)
        \\
        \\# Article title
        \\
        \\Article body text that is long enough to count as the content of the page here.
        \\
        \\Related stuff
        \\
        \\Cookie consent
        \\
        \\Copyright
        \\
    );
    try page.expectMarkdown(markup, .{ .mode = .fit },
        \\# Article title
        \\
        \\Article body text that is long enough to count as the content of the page here.
        \\
    );
    // The main heading inside removed chrome is kept; with no h1, the title.
    try page.expectMarkdown(
        \\<!doctype html><head><title>Doc title</title></head><body><header><h1>Site Heading</h1></header><main><p>Main content paragraph with enough words to stay.</p></main></body>
    , .{ .mode = .fit },
        \\# Site Heading
        \\
        \\Main content paragraph with enough words to stay.
        \\
    );
    try page.expectMarkdown(
        \\<!doctype html><head><title>Doc title</title></head><body><main><p>Main content paragraph with enough words to stay.</p></main></body>
    , .{ .mode = .fit },
        \\# Doc title
        \\
        \\Main content paragraph with enough words to stay.
        \\
    );
}

test "markdown: fit mode falls back to raw when it would remove most of the text, and says so" {
    var page = try Page.init();
    defer page.deinit();
    try page.load(
        \\<!doctype html><body><nav>Lots of navigation text here that outweighs everything else on the page by far, really a lot of it.</nav><p>Tiny</p></body>
    );
    var result = try page.dump(.{ .format = .markdown, .markdown = .{ .mode = .fit } });
    defer result.deinit(testing.allocator);
    try testing.expect(result.fell_back_to_raw);
    try testing.expectEqualStrings(
        \\Lots of navigation text here that outweighs everything else on the page by far, really a lot of it.
        \\
        \\Tiny
        \\
    , result.text);
}

test "markdown: front matter from the document" {
    var page = try Page.init();
    defer page.deinit();
    try page.expectMarkdown(
        \\<!doctype html><html lang="en"><head><title>Front "Page"</title><link rel="canonical" href="/canon"><meta name="description" content="A description."></head><body><p>Body</p></body></html>
    , .{ .front_matter = true },
        \\---
        \\title: "Front \"Page\""
        \\url: "https://md.test/docs/page.html"
        \\canonical: "https://md.test/canon"
        \\lang: "en"
        \\description: "A description."
        \\---
        \\
        \\Body
        \\
    );
}

test "dump: html is the root element's markup; a selector names a subtree; the byte cap truncates" {
    var page = try Page.init();
    defer page.deinit();
    try page.load("<!doctype html><html><head></head><body><section id=\"a\"><h2>A</h2></section><section id=\"b\"><h2>B</h2><p>Bee</p></section></body></html>");
    {
        var result = try page.dump(.{ .format = .html });
        defer result.deinit(testing.allocator);
        try testing.expectEqualStrings("<html><head></head><body><section id=\"a\"><h2>A</h2></section><section id=\"b\"><h2>B</h2><p>Bee</p></section></body></html>\n", result.text);
    }
    {
        var result = try page.dump(.{ .format = .html, .selector = "#b" });
        defer result.deinit(testing.allocator);
        try testing.expectEqualStrings("<section id=\"b\"><h2>B</h2><p>Bee</p></section>\n", result.text);
    }
    {
        var result = try page.dump(.{ .format = .markdown, .selector = "#b" });
        defer result.deinit(testing.allocator);
        try testing.expectEqualStrings("## B\n\nBee\n", result.text);
    }
    try testing.expectError(error.NoMatch, page.dump(.{ .format = .markdown, .selector = ".nope" }));
    try testing.expectError(error.InvalidSelector, page.dump(.{ .format = .markdown, .selector = "[[" }));

    try page.load("<!doctype html><body><p>first paragraph</p><p>second paragraph</p></body>");
    {
        var result = try page.dump(.{ .format = .markdown, .max_bytes = 20 });
        defer result.deinit(testing.allocator);
        try testing.expect(result.truncated);
        try testing.expectEqualStrings("first paragraph\n\n[truncated]\n", result.text);
    }
    {
        var result = try page.dump(.{ .format = .markdown, .max_bytes = 1000 });
        defer result.deinit(testing.allocator);
        try testing.expect(!result.truncated);
        try testing.expectEqualStrings("first paragraph\n\nsecond paragraph\n", result.text);
    }
}

test "dump: a deep tree is walked without recursion" {
    var page = try Page.init();
    defer page.deinit();
    var markup: std.ArrayList(u8) = .empty;
    defer markup.deinit(testing.allocator);
    try markup.appendSlice(testing.allocator, "<!doctype html><body>");
    for (0..5000) |_| try markup.appendSlice(testing.allocator, "<div><span>");
    try markup.appendSlice(testing.allocator, "deep");
    try page.load(markup.items);
    var result = try page.dump(.{ .format = .markdown });
    defer result.deinit(testing.allocator);
    try testing.expect(std.mem.indexOf(u8, result.text, "deep") != null);
}
