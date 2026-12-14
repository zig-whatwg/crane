//! GitHub #425: style resolution collected at most 32 attribute names of an
//! element, each of at most 48 bytes (engine.collectMatched's fixed
//! buffers), and skipped the rest without a word. A rule the sheet files
//! under an attribute name (sheet.Contents.Buckets.attribute: its subject
//! compound's only key is an attribute selector) never became a candidate
//! for an element whose matching attribute was its 33rd or later, or had a
//! longer name: a wrong style. These tests give the attribute both ways.
const std = @import("std");
const helpers = @import("edges_node_holders_helpers.zig");

fn longAttributeName() !void {
    const page = try helpers.Page.open();
    defer page.close();
    try page.run(
        \\const name = 'data-' + 'x'.repeat(60);
        \\document.head.innerHTML = '<style>[' + name + '] { color: rgb(9, 9, 9) }</style>';
        \\const e = document.createElement('span');
        \\e.setAttribute(name, '');
        \\document.body.append(e);
        \\const color = getComputedStyle(e).color;
        \\if (color !== 'rgb(9, 9, 9)') throw new Error('a 65-byte attribute name: ' + color);
    );
}

test "a rule keyed on an attribute whose name is longer than 48 bytes matches the element carrying it" {
    try helpers.onFreshThread(longAttributeName);
}

fn fortiethAttribute() !void {
    const page = try helpers.Page.open();
    defer page.close();
    try page.run(
        \\document.head.innerHTML = '<style>[a40] { color: rgb(8, 8, 8) } [a3] { margin: 1px }</style>';
        \\const e = document.createElement('span');
        \\for (let i = 1; i <= 40; i++) e.setAttribute('a' + i, String(i));
        \\document.body.append(e);
        \\const style = getComputedStyle(e);
        \\if (style.color !== 'rgb(8, 8, 8)') throw new Error('the 40th attribute: ' + style.color);
        \\if (style.marginTop !== '1px') throw new Error('the 3rd attribute: ' + style.marginTop);
    );
}

test "a rule keyed on an element's 40th attribute matches it" {
    try helpers.onFreshThread(fortiethAttribute);
}
