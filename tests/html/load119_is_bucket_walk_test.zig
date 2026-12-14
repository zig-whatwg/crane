//! GitHub #119 ([rulings load119-38, load119-39] (iv-c)): the styles of
//! rules filed under a key their subject compound's :is() or :where()
//! arguments share (dom.style.sheet.sharedArgumentKey) - through the update
//! walk, a read, and a class change that gives an element the key. Debug
//! builds also check, for every element resolved, that no such rule
//! matches an element without its key (engine.checkArgumentKeyed): the
//! candidates it was left out of.
const std = @import("std");
const helpers = @import("edges_node_holders_helpers.zig");

fn argumentKeyedStyles() !void {
    const page = try helpers.Page.open();
    defer page.close();
    try page.run(
        \\document.head.innerHTML = `<style>
        \\  :is(.x:hover, .x.on) { color: rgb(9, 9, 9) }
        \\  :is(.btn, .btn.big)::before { content: "b" }
        \\  .card, .card.wide { margin: 1px; &.on { color: rgb(7, 7, 7) } }
        \\  :where(#a.k, #a:focus) { color: rgb(5, 5, 5) }
        \\  :is([data-k="1"], [data-k="2"]) { color: rgb(3, 3, 3) }
        \\  p, span, div, i, b { transition: opacity 0.2s }
        \\</style>`;
        \\document.body.innerHTML = '<p class="x on" id="p1">a</p><p class="y on" id="p2">b</p>' +
        \\  '<span class="btn" id="b1">c</span><span class="big" id="b2">d</span>' +
        \\  '<div class="card on" id="c1">e</div><div class="on" id="c2">f</div>' +
        \\  '<i id="a" class="k">g</i><b data-k="2" id="k2">h</b><b data-k="3" id="k3">i</b>';
        \\document.body.clientHeight;
        \\document.documentElement.style.setProperty('--walk', '1');
        \\document.body.clientHeight;
        \\const $ = (id) => document.getElementById(id);
        \\const color = (id) => getComputedStyle($(id)).color;
        \\const expect = (what, got, want) => { if (got !== want) throw new Error(what + ': ' + got + ', expected ' + want); };
        \\expect('.x.on', color('p1'), 'rgb(9, 9, 9)');
        \\expect('.y.on', color('p2'), 'rgb(0, 0, 0)');
        \\expect('.btn::before', getComputedStyle($('b1'), '::before').content, '"b"');
        \\expect('.big::before', getComputedStyle($('b2'), '::before').content, 'none');
        \\expect('nested .card.on', color('c1'), 'rgb(7, 7, 7)');
        \\expect('.on without .card', color('c2'), 'rgb(0, 0, 0)');
        \\expect('#a.k', color('a'), 'rgb(5, 5, 5)');
        \\expect('[data-k="2"]', color('k2'), 'rgb(3, 3, 3)');
        \\expect('[data-k="3"]', color('k3'), 'rgb(0, 0, 0)');
        \\// The key arrives with a class change: the element's candidates
        \\// hold the rule from then on.
        \\$('p2').classList.add('x');
        \\$('c2').classList.add('card');
        \\document.body.clientHeight;
        \\expect('.y.on given .x', color('p2'), 'rgb(9, 9, 9)');
        \\expect('.on given .card', color('c2'), 'rgb(7, 7, 7)');
    );
}

test "rules filed by their :is() or :where() arguments' shared key style the elements carrying it, and only those" {
    try helpers.onFreshThread(argumentKeyedStyles);
}
