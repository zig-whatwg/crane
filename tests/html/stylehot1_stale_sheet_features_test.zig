//! A style sheet edited, then a class changed before the next style read:
//! the class change's invalidation (dom/style/invalidation.zig) asks the
//! engine for the active sheets' invalidation features
//! (StyleEngine.invalidationFeatures), and the active sheets are stale - the
//! edit replaced the sheet's contents and freed the old ones, and only the
//! next read rebuilds them (ensureActive). Building the features from them
//! read freed selectors: a use-after-free, which the test allocator's poison
//! turns into a crash ("switch on corrupt value" in Features.addCompound;
//! tests/html/instances_style_sheets_test.zig hit it from a child-list
//! change). The features are built only from active sheets that are
//! current; a stale view leaves the change to the whole document, as before
//! the invalidation existed.
const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const helpers = @import("edges_node_holders_helpers.zig");

fn styleEditThenClassChange() !void {
    const page = try helpers.Page.open();
    defer page.close();
    try page.run(
        \\document.head.innerHTML = '<style id="s">.a .b { color: rgb(1, 2, 3); } .x + .y { color: rgb(4, 5, 6); }</style>';
        \\document.body.innerHTML = '<div id="d" class="a"><p id="p" class="b"></p></div><div class="x"></div><div id="y" class="y"></div>';
        \\globalThis.$ = (id) => document.getElementById(id);
        \\if (getComputedStyle($('p')).color !== 'rgb(1, 2, 3)') throw new Error('p: ' + getComputedStyle($('p')).color);
    );
    // The sheet's text replaced (its old contents freed), then classes
    // changed before any read: each change asks for the features of the
    // sheets the last read built.
    try page.run(
        \\$('s').textContent = '.c .b { color: rgb(7, 8, 9); } .z ~ .y { color: rgb(10, 11, 12); }';
        \\$('d').className = 'c';
        \\$('y').previousElementSibling.className = 'z';
        \\if (getComputedStyle($('p')).color !== 'rgb(7, 8, 9)') throw new Error('p after: ' + getComputedStyle($('p')).color);
        \\if (getComputedStyle($('y')).color !== 'rgb(10, 11, 12)') throw new Error('y after: ' + getComputedStyle($('y')).color);
    );
    // The same through the CSSOM: a rule inserted and one deleted, then a
    // class change before the read.
    try page.run(
        \\const sheet = $('s').sheet;
        \\sheet.insertRule('.q .b { color: rgb(13, 14, 15); }', 0);
        \\sheet.deleteRule(1);
        \\$('d').className = 'q';
        \\if (getComputedStyle($('p')).color !== 'rgb(13, 14, 15)') throw new Error('p cssom: ' + getComputedStyle($('p')).color);
    );
}

test "a style sheet edited, then a class changed before the next read, reads no freed selector" {
    try helpers.onFreshThread(styleEditThenClassChange);
}
