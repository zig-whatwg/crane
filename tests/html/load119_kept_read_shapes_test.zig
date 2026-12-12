//! GitHub #119 ([rulings load119-18, load119-19]): F2a' lets the step-16
//! update skip the subtree of an element a read refreshed with its serial
//! kept. PR #412's author found that letting "carrier" elements keep their
//! serial gave stale styles for rules like `q[x] span { color }`: the
//! descendant marking does not reach the subject, and the moved-serial
//! cascade is what re-resolves it. These tests run that shape and its kin -
//! an attribute and a class in ancestor position, `+` and `~` combinators,
//! :has() and :is() - through a mark, a forced read of the marked element,
//! and the update, then read every subject's computed value, after setting
//! the trigger and after removing it. Each expected value is the one the
//! rules give the subject: a stale cache answers the old one.
//!
//! [ruling load119-22] (F2c) adds the positional shapes: :first-of-type,
//! :nth-child(), :nth-last-child(), :first-child and :last-child in an
//! ancestor position, one left of `~`, and one whose subject names nothing,
//! the trigger a sibling inserted beside the marked element or removed.
const std = @import("std");
const helpers = @import("edges_node_holders_helpers.zig");

const Shape = struct {
    name: []const u8,
    /// Sheets (a transition makes a geometry read update style).
    css: []const u8,
    /// Body markup: #anc (the element marked), subjects with class `s`.
    html: []const u8,
    /// Sets the trigger (`on` true) or removes it: a JS function body of `on`.
    flip: []const u8,
    /// The element the forced read resolves.
    read: []const u8,
    on: []const u8,
    off: []const u8,
};

const shapes = [_]Shape{
    .{ .name = "attribute in ancestor position (q[x] span)", .css = "q[x] span { color: rgb(200, 0, 0) }", .html = "<q id=\"anc\"><span class=\"s\">a</span><b><span class=\"s\">b</span></b></q>", .flip = "on ? anc.setAttribute('x', '') : anc.removeAttribute('x')", .read = "anc", .on = "rgb(200, 0, 0)", .off = "rgb(1, 2, 3)" },
    .{ .name = "attribute in ancestor and subject position", .css = "q[x] { margin-left: 1px } q[x] span { color: rgb(200, 0, 0) }", .html = "<q id=\"anc\"><span class=\"s\">a</span><i><span class=\"s\">b</span></i></q>", .flip = "on ? anc.setAttribute('x', '1') : anc.removeAttribute('x')", .read = "anc", .on = "rgb(200, 0, 0)", .off = "rgb(1, 2, 3)" },
    .{ .name = "class in ancestor position (.a .s)", .css = ".a .s { color: rgb(200, 0, 0) }", .html = "<div id=\"anc\"><p><span class=\"s\">a</span></p><span class=\"s\">b</span></div>", .flip = "anc.classList.toggle('a', on)", .read = "anc", .on = "rgb(200, 0, 0)", .off = "rgb(1, 2, 3)" },
    .{ .name = "class in ancestor and subject position", .css = ".a { padding-left: 1px } .a > .s { color: rgb(200, 0, 0) }", .html = "<div id=\"anc\"><span class=\"s\">a</span><span class=\"s\">b</span></div>", .flip = "anc.classList.toggle('a', on)", .read = "anc", .on = "rgb(200, 0, 0)", .off = "rgb(1, 2, 3)" },
    .{ .name = "next-sibling combinator (.a + .s)", .css = ".a + .s { color: rgb(200, 0, 0) }", .html = "<div id=\"anc\">x</div><span class=\"s\">a</span>", .flip = "anc.classList.toggle('a', on)", .read = "anc", .on = "rgb(200, 0, 0)", .off = "rgb(1, 2, 3)" },
    .{ .name = "subsequent-sibling combinator with a descendant (.a ~ div .s)", .css = ".a ~ div .s { color: rgb(200, 0, 0) }", .html = "<div id=\"anc\">x</div><p>y</p><div><span class=\"s\">a</span></div>", .flip = "anc.classList.toggle('a', on)", .read = "anc", .on = "rgb(200, 0, 0)", .off = "rgb(1, 2, 3)" },
    .{ .name = ":has() in ancestor position (div:has(.h) .s)", .css = "div:has(.h) .s { color: rgb(200, 0, 0) }", .html = "<div id=\"anc\"><i id=\"t\">t</i><p><span class=\"s\">a</span></p></div>", .flip = "document.getElementById('t').classList.toggle('h', on)", .read = "anc", .on = "rgb(200, 0, 0)", .off = "rgb(1, 2, 3)" },
    .{ .name = ":is() in ancestor position (:is(.a, .z) .s)", .css = ":is(.a, .z) .s { color: rgb(200, 0, 0) }", .html = "<div id=\"anc\"><span class=\"s\">a</span><p><span class=\"s\">b</span></p></div>", .flip = "anc.classList.toggle('a', on)", .read = "anc", .on = "rgb(200, 0, 0)", .off = "rgb(1, 2, 3)" },
    // [ruling load119-22] (F2c): positional pseudo-classes in an ancestor
    // position, the trigger a sibling inserted beside #anc or removed.
    .{ .name = ":first-of-type in ancestor position (.a:first-of-type .s)", .css = ".a:first-of-type .s { color: rgb(200, 0, 0) }", .html = "<section><div id=\"anc\" class=\"a\"><span class=\"s\">a</span><p><span class=\"s\">b</span></p></div></section>", .flip = "on ? anc.before(Object.assign(document.createElement('div'), { id: 'sib' })) : document.getElementById('sib').remove()", .read = "anc", .on = "rgb(1, 2, 3)", .off = "rgb(200, 0, 0)" },
    .{ .name = ":nth-child() in ancestor position (.a:nth-child(2) .s)", .css = ".a:nth-child(2) .s { color: rgb(200, 0, 0) }", .html = "<section><i>i</i><div id=\"anc\" class=\"a\"><span class=\"s\">a</span><p><span class=\"s\">b</span></p></div></section>", .flip = "on ? anc.before(Object.assign(document.createElement('b'), { id: 'sib' })) : document.getElementById('sib').remove()", .read = "anc", .on = "rgb(1, 2, 3)", .off = "rgb(200, 0, 0)" },
    .{ .name = ":nth-last-child() in ancestor position (.a:nth-last-child(1) .s)", .css = ".a:nth-last-child(1) .s { color: rgb(200, 0, 0) }", .html = "<section><div id=\"anc\" class=\"a\"><span class=\"s\">a</span><p><span class=\"s\">b</span></p></div></section>", .flip = "on ? anc.after(Object.assign(document.createElement('b'), { id: 'sib' })) : document.getElementById('sib').remove()", .read = "anc", .on = "rgb(1, 2, 3)", .off = "rgb(200, 0, 0)" },
    .{ .name = ":first-child in ancestor position (.a:first-child .s)", .css = ".a:first-child .s { color: rgb(200, 0, 0) }", .html = "<section><div id=\"anc\" class=\"a\"><span class=\"s\">a</span><p><span class=\"s\">b</span></p></div></section>", .flip = "on ? anc.before(Object.assign(document.createElement('b'), { id: 'sib' })) : document.getElementById('sib').remove()", .read = "anc", .on = "rgb(1, 2, 3)", .off = "rgb(200, 0, 0)" },
    .{ .name = ":last-child in ancestor position (.a:last-child .s)", .css = ".a:last-child .s { color: rgb(200, 0, 0) }", .html = "<section><div id=\"anc\" class=\"a\"><span class=\"s\">a</span><p><span class=\"s\">b</span></p></div></section>", .flip = "on ? anc.after(Object.assign(document.createElement('b'), { id: 'sib' })) : document.getElementById('sib').remove()", .read = "anc", .on = "rgb(1, 2, 3)", .off = "rgb(200, 0, 0)" },
    .{ .name = ":first-of-type left of ~ (.a:first-of-type ~ .s)", .css = ".a:first-of-type ~ .s { color: rgb(200, 0, 0) }", .html = "<section><div id=\"anc\" class=\"a\">x</div><span class=\"s\">a</span><p class=\"s\">b</p></section>", .flip = "on ? anc.before(Object.assign(document.createElement('div'), { id: 'sib' })) : document.getElementById('sib').remove()", .read = "anc", .on = "rgb(1, 2, 3)", .off = "rgb(200, 0, 0)" },
    .{ .name = ":first-of-type in ancestor position, a universal subject (.a:first-of-type *)", .css = ".a:first-of-type * { color: rgb(200, 0, 0) }", .html = "<section><div id=\"anc\" class=\"a\"><span class=\"s\">a</span><p><span class=\"s\">b</span></p></div></section>", .flip = "on ? anc.before(Object.assign(document.createElement('div'), { id: 'sib' })) : document.getElementById('sib').remove()", .read = "anc", .on = "rgb(1, 2, 3)", .off = "rgb(200, 0, 0)" },
    .{ .name = "subject-only class first, then an ancestor attribute (q.on, q[x] span)", .css = "q.on { color: rgb(1, 2, 3) } q[x] span { color: rgb(200, 0, 0) }", .html = "<q id=\"anc\"><span class=\"s\">a</span></q>", .flip = "anc.classList.toggle('on', on); getComputedStyle(anc).color; on ? anc.setAttribute('x', '') : anc.removeAttribute('x')", .read = "anc", .on = "rgb(200, 0, 0)", .off = "rgb(1, 2, 3)" },
};

fn runShape(comptime shape: Shape) !void {
    const page = try helpers.Page.open();
    defer page.close();
    try page.run("document.head.innerHTML = '<style>body { color: rgb(1, 2, 3); transition: opacity 0.2s } " ++ shape.css ++ "</style>'; document.body.innerHTML = '" ++ shape.html ++ "<div id=\"other\">o</div>'; document.getElementById('other').clientHeight;");
    // A mark, a forced read of the marked element, the update; then each
    // subject's value - after setting the trigger and after removing it,
    // twice over.
    try page.run(
        \\globalThis.check = (want, what) => {
        \\  for (const s of document.querySelectorAll('.s')) {
        \\    const got = getComputedStyle(s).color;
        \\    if (got !== want) throw new Error(what + ': a subject reads ' + got + ', expected ' + want);
        \\  }
        \\};
    );
    inline for (.{ true, false, true, false }) |on| {
        const value = if (on) shape.on else shape.off;
        try page.run("{ const anc = document.getElementById('anc'); const on = " ++ (if (on) "true" else "false") ++ "; " ++ shape.flip ++ "; getComputedStyle(document.getElementById('" ++ shape.read ++ "')).color; document.getElementById('other').clientHeight; check('" ++ value ++ "', '" ++ shape.name ++ (if (on) " set" else " removed") ++ "'); }");
    }
}

test "after a mark and a forced read of the marked element, every subject of an ancestor, sibling, :has(), :is() and positional shape reads its new value" {
    inline for (shapes) |shape| {
        const Run = struct {
            fn run() !void {
                try runShape(shape);
            }
        };
        try helpers.onFreshThread(Run.run);
    }
}
