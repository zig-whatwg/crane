//! GitHub #119 ([rulings nyt1-1, load119-15], F3a): a style update resolved
//! about three styles per element - the element's, its ::before's and its
//! ::after's - on nytimes.com and espn.com, where no rule makes a box for
//! most elements' ::before and ::after (nyt1's trace: resolved/walked 3.0,
//! wpt-results/lanes/nyt1/predcl-c9b6e5cf0). The rendering step's resource
//! passes read every element's ::before and ::after style to find their
//! images and fonts, which cached one per element, and every later update
//! resolved each cached pseudo-element style again.
//!
//! A browser makes a ::before or ::after only where a rule for it matched
//! the element (Blink: ElementRuleCollector::DidMatchRule ->
//! ComputedStyle::SetHasPseudoElementStyle, then
//! Element::CanGeneratePseudoElement and UpdatePseudoElement make only those;
//! core/css/element_rule_collector.cc, core/dom/element.cc, read for the
//! design); the style of one that has no box is computed when script asks
//! for it (getComputedStyle(element, '::before')). These tests count the
//! styles an update resolves after the rendering steps ran, and pin
//! getComputedStyle's answer for a ::before no rule matches.
const std = @import("std");
const testing = std.testing;
const runtime = @import("runtime");
const dom = @import("dom");
const helpers = @import("edges_node_holders_helpers.zig");

fn documentOf(page: helpers.Page) *runtime.Instance {
    return page.browser.current_context.?.document_instance.?;
}

/// How many styles (elements and pseudo-elements) `source` resolved.
fn resolutionsDuring(page: helpers.Page, source: []const u8) !u64 {
    const realm = documentOf(page).ctx;
    const before = dom.animations.effect_stack.nextStyleSerial(realm);
    if (before == 0) return error.NoStyleSerialCounter;
    try page.run(source);
    const after = dom.animations.effect_stack.nextStyleSerial(realm);
    return after - before - 1;
}

const png = "data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==";

fn updateResolvesOneStylePerElement() !void {
    const page = try helpers.Page.open();
    defer page.close();
    // 1,000 elements; a ::before rule for one in fifty, a CSS image on some,
    // a web font, and a transition (so a geometry read updates style).
    try page.run("document.head.innerHTML = '<style>@font-face { font-family: F; src: url(data:font/woff2;base64,AAAA) } body { font-family: F, sans-serif; transition: opacity 0.2s } .bg { background-image: url(" ++ png ++ ") } .gen::before { content: \"g\" }</style>';");
    try page.run(
        \\let html = '';
        \\for (let i = 0; i < 500; i++) html += '<div class="' + (i % 10 === 0 ? 'bg' : '') + (i % 50 === 0 ? ' gen' : '') + '"><span>t' + i + '</span></div>';
        \\document.body.innerHTML = html + '<p id="probe">p</p>';
        \\document.getElementById('probe').clientHeight;
    );
    // The rendering steps' resource passes run over the document.
    try page.settle();
    try page.settle();
    // A change every element inherits: the next update resolves them all.
    const resolved = try resolutionsDuring(page, "document.body.style.color = 'rgb(1, 2, 3)'; document.getElementById('probe').clientHeight;");
    if (resolved > 1_100) std.debug.print("an update of 1,002 elements resolved {d} styles\n", .{resolved});
    // The elements (1,002 with body and probe) and the ten ::before a rule
    // makes - not a ::before and an ::after for each.
    try testing.expect(resolved <= 1_100);
    try page.run(
        \\if (getComputedStyle(document.querySelector('span')).color !== 'rgb(1, 2, 3)') throw new Error('span color: ' + getComputedStyle(document.querySelector('span')).color);
        \\if (getComputedStyle(document.querySelector('.gen'), '::before').color !== 'rgb(1, 2, 3)') throw new Error('.gen::before color: ' + getComputedStyle(document.querySelector('.gen'), '::before').color);
    );
}

test "an update resolves one style per element, and ::before or ::after only where a rule makes one" {
    try helpers.onFreshThread(updateResolvesOneStylePerElement);
}

fn unmatchedPseudoAnswersOnDemand() !void {
    const page = try helpers.Page.open();
    defer page.close();
    try page.run(
        \\document.head.innerHTML = '<style>body { transition: opacity 0.2s } .a { color: rgb(10, 20, 30) } .b { color: rgb(40, 50, 60) } .gen::after { content: "x"; color: rgb(7, 8, 9) }</style>';
        \\document.body.innerHTML = '<div id="d" class="a">d</div><div id="g" class="gen a">g</div>';
    );
    try page.settle();
    try page.settle();
    // No rule makes #d's ::before or ::after: getComputedStyle still
    // answers, from #d's style, and follows it when it changes.
    try page.run(
        \\const d = document.getElementById('d'), g = document.getElementById('g');
        \\const expect = (what, got, want) => { if (got !== want) throw new Error(what + ': ' + got + ', expected ' + want); };
        \\expect('#d::before content', getComputedStyle(d, '::before').content, 'none');
        \\expect('#d::before color', getComputedStyle(d, '::before').color, 'rgb(10, 20, 30)');
        \\expect('#d::after color', getComputedStyle(d, '::after').color, 'rgb(10, 20, 30)');
        \\d.className = 'b';
        \\d.clientHeight;
        \\expect('#d::before color after the change', getComputedStyle(d, '::before').color, 'rgb(40, 50, 60)');
        \\expect('#d::after color after the change', getComputedStyle(d, '::after').color, 'rgb(40, 50, 60)');
        \\expect('#g::after content', getComputedStyle(g, '::after').content, '"x"');
        \\expect('#g::after color', getComputedStyle(g, '::after').color, 'rgb(7, 8, 9)');
        \\expect('#g::before color', getComputedStyle(g, '::before').color, 'rgb(10, 20, 30)');
        \\g.className = 'gen b';
        \\g.clientHeight;
        \\expect('#g::before color after the change', getComputedStyle(g, '::before').color, 'rgb(40, 50, 60)');
        \\expect('#g::after color after the change', getComputedStyle(g, '::after').color, 'rgb(7, 8, 9)');
    );
    // A later rendering step changes nothing of it.
    try page.settle();
    try page.run(
        \\if (getComputedStyle(document.getElementById('d'), '::before').color !== 'rgb(40, 50, 60)') throw new Error('#d::before after a step: ' + getComputedStyle(document.getElementById('d'), '::before').color);
    );
}

test "getComputedStyle answers for a ::before or ::after no rule makes, and follows its element" {
    try helpers.onFreshThread(unmatchedPseudoAnswersOnDemand);
}
