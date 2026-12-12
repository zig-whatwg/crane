//! GitHub #119 ([rulings load119-6, -7]): a style update split each
//! element's class attribute once per style sheet. The rule-bucket look-up
//! that finds an element's candidate rules (dom.style.sheet Contents.
//! collectCandidates, and Buckets.Keyed.collect for ::before, ::after and
//! ::marker) tokenized `class_name` for the UA sheet, for every author sheet
//! and again for each generated-content request - on every element of every
//! update. On techcrunch.com, with the class checks themselves already
//! reading token lists (#315), that split was the top function of the style
//! work forced by layout reads (mem.TokenIterator.next, under
//! collectCandidates and Keyed.collect).
//!
//! A browser splits a class value once: Blink's ElementRuleCollector::
//! CollectMatchingRules loops over `element.ClassNames()` - the element's
//! SpaceSplitString, its AtomicStrings split once per value - for each
//! RuleSet, looking up ClassRules(atom) (core/css/element_rule_collector.cc;
//! core/dom/space_split_string.h; read for the design). These tests count
//! the passes over class values' bytes (attribute_values.Table.class_scans,
//! debug builds), the candidate collection's included (sheet.ElementKeys
//! `class_scans`): one element with a class value of several tokens, under
//! several author sheets with generated-content rules, is split at most once.
const std = @import("std");
const runtime = @import("runtime");
const dom = @import("dom");
const helpers = @import("edges_node_holders_helpers.zig");

fn classScans(page: helpers.Page) usize {
    const document = page.browser.current_context.?.document_instance.?;
    const scope = document.ctx.browser_scope orelse return 0;
    const table = dom.attribute_values.tableOf(scope) orelse return 0;
    return table.class_scans;
}

fn oneElementManySheets() !void {
    const page = try helpers.Page.open();
    defer page.close();
    // Six author sheets, each with one-class rules, a descendant rule and
    // ::before/::after rules - so every sheet's buckets are asked for the
    // element and for its generated content.
    try page.run(
        \\{
        \\  let html = '';
        \\  for (let s = 0; s < 6; s++) {
        \\    let css = '';
        \\    for (let i = 0; i < 20; i++) css += '.k' + (s * 20 + i) + ' { margin-left: ' + (i % 7) + 'px; }\n';
        \\    css += '.k' + s + '::before { content: "b"; }\n.k' + s + '::after { content: "a"; }\n';
        \\    html += '<style>' + css + '</style>';
        \\  }
        \\  document.head.innerHTML = html;
        \\  document.body.innerHTML = '<div id="probe">x</div>';
        \\}
    );
    const before = classScans(page);
    try page.run(
        \\{ const d = document.getElementById('probe');
        \\  d.className = 'k0 k3 k21 k45 k66 k90 k117 unrelated';
        \\  if (getComputedStyle(d).marginLeft !== '3px') throw new Error('.k117 (the last sheet wins): ' + getComputedStyle(d).marginLeft);
        \\  if (getComputedStyle(d, '::before').content !== '"b"') throw new Error('.k0::before: ' + getComputedStyle(d, '::before').content); }
    );
    const scans = classScans(page) - before;
    if (scans > 1) std.debug.print("one element under 6 sheets: {d} passes over its class value's bytes\n", .{scans});
    // Its value is split once - its token list - whatever the number of
    // sheets or generated-content requests.
    try std.testing.expect(scans <= 1);
}

test "a style update splits an element's class value once, not once per style sheet and generated-content request" {
    try helpers.onFreshThread(oneElementManySheets);
}

fn rulesStillMatch() !void {
    const page = try helpers.Page.open();
    defer page.close();
    // The same buckets give the same rules: a class in the middle of the
    // value, one at its end, a generated-content rule, a class no sheet
    // names, a duplicate token, and a change read back.
    try page.run(
        \\document.head.innerHTML = '<style>.mid { margin-left: 4px; } .end { padding-left: 5px; } .gen::before { content: "g"; color: rgb(1, 2, 3); }</style><style>.other { margin-top: 6px; }</style>';
        \\const e = document.createElement('div'); e.className = ' x  mid other\tend mid gen '; document.body.appendChild(e);
        \\const cs = getComputedStyle(e);
        \\if (cs.marginLeft !== '4px') throw new Error('.mid: ' + cs.marginLeft);
        \\if (cs.paddingLeft !== '5px') throw new Error('.end: ' + cs.paddingLeft);
        \\if (cs.marginTop !== '6px') throw new Error('.other (second sheet): ' + cs.marginTop);
        \\if (getComputedStyle(e, '::before').color !== 'rgb(1, 2, 3)') throw new Error('.gen::before: ' + getComputedStyle(e, '::before').color);
        \\e.className = 'end';
        \\if (getComputedStyle(e).marginLeft !== '0px') throw new Error('after the change, .mid still applies');
        \\if (getComputedStyle(e).paddingLeft !== '5px') throw new Error('after the change, .end: ' + getComputedStyle(e).paddingLeft);
    );
}

test "the candidate rules an element's classes select are the same, whatever the value's spacing and duplicates" {
    try helpers.onFreshThread(rulesStillMatch);
}
