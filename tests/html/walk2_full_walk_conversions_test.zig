//! GitHub #427 step 3: two causes of full-document style updates that the
//! nytimes.com census named (wpt-results/lanes/walk2/census2-4134da95e),
//! each converted to a local update.
//!
//! - Adoption. A script built a node in another document and inserted it
//!   into the page: refcount.nodeDocumentChanged moves both documents' tree
//!   versions for every adopted node, and no style hook said the move was
//!   handled, so the next geometry read resolved the whole page (forced
//!   walks of 320-355 ms whose window held only the adoption). An adopted
//!   node is always out of the tree (DOM "adopt" removes it from its parent
//!   first), so no cached style reads it, and its insertion is marked as any
//!   insertion is. Blink restyles nothing when it adopts
//!   (TreeScopeAdopter::MoveTreeToNewScope moves the donating document's
//!   DOM tree version for its collection caches only; read for the idea).
//! - @keyframes in a shadow tree's sheet. findKeyframes looks a name up from
//!   the declaring tree outward through the hosts, so a shadow tree's
//!   @keyframes reach only that tree, its host and the trees inside it -
//!   what invalidateShadowScope invalidates for a scoped sheet change.
//!
//! Each case counts the full updates its read makes (dom.style.engine.
//! styleUpdateCounts) and checks the styles it produces.
const std = @import("std");
const testing = std.testing;
const runtime = @import("runtime");
const dom = @import("dom");
const helpers = @import("edges_node_holders_helpers.zig");

const update_counts = dom.style.engine.update_counts;

fn documentOf(page: helpers.Page) *runtime.Instance {
    return page.browser.current_context.?.document_instance.?;
}

fn fullReads(page: helpers.Page) !u32 {
    const counts = dom.style.engine.styleUpdateCounts(documentOf(page)) orelse return error.NoRareStyleState;
    return counts.full[@backingInt(update_counts.Caller.forced_read)];
}

fn causeOf(page: helpers.Page, cause: update_counts.Cause) !u32 {
    const counts = dom.style.engine.styleUpdateCounts(documentOf(page)) orelse return error.NoRareStyleState;
    return counts.of(.forced_read, cause);
}

/// A page whose sheet declares a transition (a geometry read updates
/// style), styled once.
fn openPage() !helpers.Page {
    const page = try helpers.Page.open();
    errdefer page.close();
    try page.run(
        \\document.head.innerHTML = '<style>.box { transition: opacity 0.2s } .made span { color: rgb(1, 2, 3) }</style>';
        \\let html = '<div class="box" id="box">';
        \\for (let i = 0; i < 50; i++) html += '<p><span>s' + i + '</span></p>';
        \\document.body.innerHTML = html + '</div><div id="host"></div><div id="probe">p</div>';
        \\document.getElementById('probe').clientHeight;
    );
    return page;
}

fn adoptedSubtreeNeedsNoFullUpdate() !void {
    const page = try openPage();
    defer page.close();
    const before = try fullReads(page);
    const tree_before = try causeOf(page, .tree);
    // Built in another document, then inserted: DOM "adopt" runs for the
    // div and each of its descendants.
    try page.run(
        \\const other = document.implementation.createHTMLDocument('');
        \\const made = other.createElement('div');
        \\made.className = 'made';
        \\made.innerHTML = '<!--c--><span id="adopted">x</span>';
        \\document.body.appendChild(made);
        \\document.getElementById('probe').clientHeight;
        \\if (getComputedStyle(document.getElementById('adopted')).color !== 'rgb(1, 2, 3)') throw new Error('adopted span: ' + getComputedStyle(document.getElementById('adopted')).color);
        \\document.getElementById('probe').clientHeight;
    );
    try testing.expectEqual(tree_before, try causeOf(page, .tree));
    try testing.expectEqual(before, try fullReads(page));
    // document.adoptNode of a detached node, then a read: the same.
    try page.run(
        \\const lone = document.implementation.createHTMLDocument('').createElement('p');
        \\document.adoptNode(lone);
        \\document.getElementById('probe').clientHeight;
    );
    try testing.expectEqual(before, try fullReads(page));
}

test "an adopted subtree's insertion updates the page's style locally, not the whole document" {
    try helpers.onFreshThread(adoptedSubtreeNeedsNoFullUpdate);
}

fn shadowKeyframesNeedNoFullUpdate() !void {
    const page = try openPage();
    defer page.close();
    const before = try fullReads(page);
    // A shadow tree gains a sheet with @keyframes its own rule animates by.
    try page.run(
        \\const root = document.getElementById('host').attachShadow({ mode: 'open' });
        \\root.innerHTML = '<style>@keyframes walk2spin { from { opacity: 0 } to { opacity: 1 } } p { animation: walk2spin 10s }</style><p id="spun">x</p>';
        \\document.getElementById('probe').clientHeight;
        \\const spun = root.getElementById('spun');
        \\if (spun.getAnimations().length !== 1) throw new Error('animations in the shadow tree: ' + spun.getAnimations().length);
        \\if (spun.getAnimations()[0].animationName !== 'walk2spin') throw new Error('animation: ' + spun.getAnimations()[0].animationName);
        \\document.getElementById('probe').clientHeight;
    );
    try testing.expectEqual(@as(u32, 0), (try causeOf(page, .sheets_rebuilt)));
    try testing.expectEqual(before, try fullReads(page));
    // The same keyframes name in the document animates nothing there.
    try page.run(
        \\const outside = document.createElement('p');
        \\outside.style.animation = 'walk2spin 10s';
        \\document.body.appendChild(outside);
        \\document.getElementById('probe').clientHeight;
        \\if (outside.getAnimations().length !== 0) throw new Error('a shadow tree\'s keyframes animated the document: ' + outside.getAnimations().length);
    );
}

test "a shadow tree gaining a sheet with @keyframes updates that tree locally, not the whole document" {
    try helpers.onFreshThread(shadowKeyframesNeedNoFullUpdate);
}

fn connectedNodeAdoptedOutStillInvalidatesItsOldParent() !void {
    const page = try helpers.Page.open();
    defer page.close();
    try page.run(
        \\document.head.innerHTML = '<style>li { transition: opacity 0.2s; color: rgb(0, 0, 0) } li:nth-child(2) { color: rgb(9, 9, 9) } #lone:empty { color: rgb(5, 5, 5) }</style>';
        \\document.body.innerHTML = '<ul id="list"><li id="a">a</li><li id="b">b</li><li id="c">c</li></ul><div id="lone"><span id="only">o</span></div><div id="probe">p</div>';
        \\document.getElementById('probe').clientHeight;
        \\if (getComputedStyle(document.getElementById('b')).color !== 'rgb(9, 9, 9)') throw new Error('b before: ' + getComputedStyle(document.getElementById('b')).color);
        \\if (getComputedStyle(document.getElementById('lone')).color === 'rgb(5, 5, 5)') throw new Error('lone empty before');
        \\// Adopted out of the page: DOM "adopt" removes each from its parent first.
        \\const other = document.implementation.createHTMLDocument('');
        \\other.adoptNode(document.getElementById('a'));
        \\other.adoptNode(document.getElementById('only'));
        \\document.getElementById('probe').clientHeight;
        \\if (getComputedStyle(document.getElementById('b')).color !== 'rgb(0, 0, 0)') throw new Error('b after its sibling left: ' + getComputedStyle(document.getElementById('b')).color);
        \\if (getComputedStyle(document.getElementById('c')).color !== 'rgb(9, 9, 9)') throw new Error('c after its sibling left: ' + getComputedStyle(document.getElementById('c')).color);
        \\if (getComputedStyle(document.getElementById('lone')).color !== 'rgb(5, 5, 5)') throw new Error('lone after its child left: ' + getComputedStyle(document.getElementById('lone')).color);
    );
}

test "a connected node adopted out of the page still invalidates its old parent through the child-list path" {
    try helpers.onFreshThread(connectedNodeAdoptedOutStillInvalidatesItsOldParent);
}

fn shadowKeyframesReachHostSlottedAndNestedTrees() !void {
    const page = try openPage();
    defer page.close();
    const before = try fullReads(page);
    // The scope's keyframes name, used by its :host and ::slotted() rules
    // and by a shadow tree inside it: the outward lookup reaches all three.
    try page.run(
        \\const host = document.getElementById('host');
        \\host.innerHTML = '<span id="light">l</span>';
        \\const root = host.attachShadow({ mode: 'open' });
        \\root.innerHTML = '<style>@keyframes walk2k { from { opacity: 0 } to { opacity: 1 } } :host { animation: walk2k 10s } ::slotted(span) { animation: walk2k 10s }</style><slot></slot><div id="inner"></div>';
        \\const nested = root.getElementById('inner').attachShadow({ mode: 'open' });
        \\nested.innerHTML = '<p id="deep" style="animation: walk2k 10s">d</p>';
        \\document.getElementById('probe').clientHeight;
        \\const names = (e) => e.getAnimations().map((a) => a.animationName).join(',');
        \\if (names(host) !== 'walk2k') throw new Error(':host: ' + names(host));
        \\if (names(document.getElementById('light')) !== 'walk2k') throw new Error('::slotted: ' + names(document.getElementById('light')));
        \\if (names(nested.getElementById('deep')) !== 'walk2k') throw new Error('nested tree: ' + names(nested.getElementById('deep')));
    );
    try testing.expectEqual(@as(u32, 0), (try causeOf(page, .sheets_rebuilt)));
    try testing.expectEqual(before, try fullReads(page));
}

test "a shadow tree's @keyframes reach its host's :host and ::slotted() rules and a shadow tree inside it, locally" {
    try helpers.onFreshThread(shadowKeyframesReachHostSlottedAndNestedTrees);
}
