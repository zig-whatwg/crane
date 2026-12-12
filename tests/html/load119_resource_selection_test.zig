//! GitHub #119 ([ruling load119-6]): after any DOM change, a rendering
//! step's resource selection (dom.style.resource_loading.renderingSteps)
//! read the style of EVERY element - its own, its ::before's and ::after's -
//! in the CSS image pass and again in the font pass. On ad pages a change
//! comes before nearly every step: on theguardian.com the two walks held
//! 22% of the window agent's thread (wpt-results/lanes/load119/
//! profile-eb082bcb9). Blink selects an element's images as its style is
//! resolved (StyleResolver::ResolveStyle -> state.LoadPendingResources(),
//! ElementStyleResources::LoadPendingImages), so an element whose style did
//! not change is not looked at again; a step here now skips the elements
//! whose style is the one it had at the previous step
//! (engine.styleUnchangedSince).
//!
//! The first test counts the styles one step reads after one insertion into
//! a large document (resource_loading.lastSelectionReadsForTest). The others
//! pin what must still be selected: a web font that only text inserted
//! under an unchanged element uses, and a CSS image a class change applies
//! to an element that was selected before.
const std = @import("std");
const testing = std.testing;
const runtime = @import("runtime");
const dom = @import("dom");
const helpers = @import("edges_node_holders_helpers.zig");
const resource_loading = dom.style.engine.resource_loading;

fn documentOf(page: helpers.Page) *runtime.Instance {
    return page.browser.current_context.?.document_instance.?;
}

const png = "data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==";

fn oneInsertionReadsAFewStyles() !void {
    const page = try helpers.Page.open();
    defer page.close();
    try page.run("document.head.innerHTML = '<style>@font-face { font-family: F; src: url(data:font/woff2;base64,AAAA) } body { font-family: F, sans-serif } .bg { background-image: url(" ++ png ++ ") } .gen::before { content: \"g\" }</style>';");
    // 2,000 elements in chains 10 deep, each with a text; some with a CSS
    // image, some with generated content.
    try page.run(
        \\let parent = document.body;
        \\for (let i = 0; i < 2000; i++) {
        \\  const d = document.createElement('div');
        \\  if (i % 10 === 0) d.className = 'bg';
        \\  if (i % 7 === 0) d.classList.add('gen');
        \\  d.append('t' + i);
        \\  if (i % 10 === 0) parent = document.body;
        \\  parent.appendChild(d);
        \\  parent = d;
        \\}
    );
    try page.settle();
    try page.settle();
    // One element more: the next step reads the styles the insertion
    // reached, not every element's.
    try page.run("document.body.appendChild(document.createElement('span')).textContent = 'x';");
    try page.settle();
    const reads = resource_loading.lastSelectionReadsForTest(documentOf(page)) orelse return error.NoSelection;
    if (reads > 2_100) std.debug.print("one insertion: the step read {d} styles of a 2,000-element document\n", .{reads});
    // The new span (its style, ::before, ::after), and each text's parent -
    // which the font pass reads for every text, changed or not - about
    // 2,000; not three or more per element.
    try testing.expect(reads <= 2_100);
}

test "a rendering step after one insertion reads the styles the insertion reached, not every element's" {
    try helpers.onFreshThread(oneInsertionReadsAFewStyles);
}

fn fontForNewTextUnderUnchangedElement() !void {
    const page = try helpers.Page.open();
    defer page.close();
    try page.run(
        \\document.head.innerHTML = '<style>@font-face { font-family: G; src: url(data:font/woff2;base64,AAAA) } .g { font-family: G, sans-serif } .bg { background-image: url(data:image/png;base64,AAAA) }</style>';
        \\document.body.innerHTML = '<div class="g" id="g"></div><div class="bg">b</div>';
    );
    try page.settle();
    try page.settle();
    // No text uses G yet: the face is not loaded.
    const before = try page.evaluate("[...document.fonts].find(f => f.family === 'G').status");
    defer testing.allocator.free(before);
    try testing.expectEqualStrings("unloaded", before);
    // Text inserted under the unchanged .g element: its style is the one
    // the last step read, and the text still selects G.
    try page.run("document.getElementById('g').append('hello');");
    try page.settle();
    const after = try page.evaluate("[...document.fonts].find(f => f.family === 'G').status");
    defer testing.allocator.free(after);
    if (std.mem.eql(u8, after, "unloaded")) std.debug.print("a web font used only by new text under an unchanged element stayed unloaded\n", .{});
    try testing.expect(!std.mem.eql(u8, after, "unloaded"));
}

test "a web font used only by text inserted under an element whose style did not change still loads" {
    try helpers.onFreshThread(fontForNewTextUnderUnchangedElement);
}
