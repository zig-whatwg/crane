//! GitHub #436 (routed to lane load119, [ruling cdp417-9]): two checks every
//! style resolution makes walked every style sheet of every tree scope - the
//! active sheets' freshness (StyleEngine.ensureActive, each sheet's contents
//! version compared with the one it was built from) and the custom-property
//! registry lookup (StyleEngine.propertyRegistry, every sheet's @property
//! rules read again whenever the document registered none). On a page whose
//! shadow trees each carry a sheet (rottentomatoes.com) one rendering update
//! spent about 5 s in these two walks.
//!
//! The engine's Rare counts them in debug builds: `freshness_walks` (a
//! freshness check that compared each sheet's version) and
//! `property_rule_scans` (a registry lookup that read the sheets' @property
//! rules). These tests read the counts across a whole-document walk that
//! changes no sheet, and check that the edits the O(1) answers skip are still
//! seen: a sheet edited in place, in the document and in a shadow tree, a
//! constructed sheet replaced, an @property rule added after a lookup found
//! none.
const std = @import("std");
const builtin = @import("builtin");
const testing = std.testing;
const dom = @import("dom");
const helpers = @import("edges_node_holders_helpers.zig");

const Counts = struct { freshness_walks: usize, property_rule_scans: usize };

fn counts(page: helpers.Page) !Counts {
    const document = page.browser.current_context.?.document_instance.?;
    const engine = dom.style.engine.engineOf(document) orelse return error.NoStyleEngine;
    const rare = engine.rare orelse return error.NoRareState;
    return .{ .freshness_walks = rare.freshness_walks, .property_rule_scans = rare.property_rule_scans };
}

/// Run `source` as a function body that throws on a failed check; the
/// thrown message, printed, fails the test.
fn expectChecks(page: helpers.Page, comptime source: []const u8) !void {
    const result = try page.evaluate("(() => { try {\n" ++ source ++ "\nreturn 'ok'; } catch (e) { return String(e && e.message || e); } })()");
    defer testing.allocator.free(result);
    if (!std.mem.eql(u8, result, "ok")) std.debug.print("check failed: {s}\n", .{result});
    try testing.expectEqualStrings("ok", result);
}

const hosts = 120;

/// `hosts` shadow hosts, each shadow tree with a sheet of its own and a few
/// elements, a document sheet with a transition (so a geometry read runs
/// the update walk), and one style read so the active sheets are built.
fn openScopedSheets() !helpers.Page {
    const page = try helpers.Page.open();
    errdefer page.close();
    try page.run(
        \\document.head.innerHTML = '<style>.host { display: block; transition: opacity 0.2s } p { color: rgb(1, 2, 3) }</style>';
        \\for (let i = 0; i < 120; i++) {
        \\  const host = document.createElement('div');
        \\  host.className = 'host';
        \\  host.id = 'host' + i;
        \\  const root = host.attachShadow({ mode: 'open' });
        \\  root.innerHTML = '<style>.inner { color: rgb(4, 5, 6) } .inner span { color: rgb(7, 8, 9) }</style><p class="inner"><span>s</span></p><p>q</p>';
        \\  document.body.append(host);
        \\}
        \\document.body.clientHeight;
        \\getComputedStyle(document.getElementById('host0').shadowRoot.querySelector('span')).color;
    );
    return page;
}

fn wholeDocumentWalkWalksNoSheet() !void {
    if (builtin.mode != .debug) return error.SkipZigTest;
    const page = try openScopedSheets();
    defer page.close();
    const before = try counts(page);
    // A custom property on the document element: every element inherits
    // it, so the update resolves every element of the document and of each
    // shadow tree again (about 600 resolutions), under the same sheets.
    try page.run(
        \\document.documentElement.style.setProperty('--walk', '1');
        \\document.body.clientHeight;
        \\const span = document.getElementById('host7').shadowRoot.querySelector('span');
        \\if (getComputedStyle(span).color !== 'rgb(7, 8, 9)') throw new Error('span: ' + getComputedStyle(span).color);
        \\if (getComputedStyle(span).getPropertyValue('--walk') !== '1') throw new Error('--walk: ' + getComputedStyle(span).getPropertyValue('--walk'));
    );
    const after = try counts(page);
    const walks = after.freshness_walks - before.freshness_walks;
    const scans = after.property_rule_scans - before.property_rule_scans;
    if (walks != 0 or scans != 0) std.debug.print("a whole-document walk under {d} shadow trees' sheets: {d} freshness walks, {d} @property scans\n", .{ hosts, walks, scans });
    try testing.expectEqual(@as(usize, 0), walks);
    try testing.expectEqual(@as(usize, 0), scans);
}

test "a whole-document walk under many shadow trees' sheets walks no sheet to check freshness or registrations" {
    try helpers.onFreshThread(wholeDocumentWalkWalksNoSheet);
}

fn editsAreSeen() !void {
    const page = try openScopedSheets();
    defer page.close();
    try expectChecks(page,
        \\const span = (i) => document.getElementById('host' + i).shadowRoot.querySelector('span');
        \\const color = (e) => getComputedStyle(e).color;
        \\// A shadow tree's sheet edited in place.
        \\document.getElementById('host3').shadowRoot.styleSheets[0].insertRule('.inner span { color: rgb(10, 11, 12) }', 2);
        \\if (color(span(3)) !== 'rgb(10, 11, 12)') throw new Error('shadow insertRule: ' + color(span(3)));
        \\if (color(span(4)) !== 'rgb(7, 8, 9)') throw new Error('other tree: ' + color(span(4)));
        \\// The document's sheet edited in place: the hosts' rule, which
        \\// each shadow tree's unstyled <p> inherits from.
        \\document.styleSheets[0].cssRules[0].style.color = 'rgb(13, 14, 15)';
        \\const q = document.getElementById('host5').shadowRoot.querySelectorAll('p')[1];
        \\if (color(q) !== 'rgb(13, 14, 15)') throw new Error('document rule edit: ' + color(q));
        \\// A constructed sheet adopted by a shadow tree, then replaced.
        \\const sheet = new CSSStyleSheet();
        \\sheet.replaceSync('span { color: rgb(16, 17, 18) !important }');
        \\document.getElementById('host6').shadowRoot.adoptedStyleSheets = [sheet];
        \\if (color(span(6)) !== 'rgb(16, 17, 18)') throw new Error('adopted: ' + color(span(6)));
        \\sheet.replaceSync('span { color: rgb(19, 20, 21) !important }');
        \\if (color(span(6)) !== 'rgb(19, 20, 21)') throw new Error('adopted replaced: ' + color(span(6)));
        \\// A sheet's media changed, and a sheet disabled.
        \\document.getElementById('host8').shadowRoot.styleSheets[0].media.mediaText = 'print';
        \\if (color(span(8)) !== 'rgb(13, 14, 15)') throw new Error('print media: ' + color(span(8)));
        \\document.getElementById('host9').shadowRoot.styleSheets[0].disabled = true;
        \\if (color(span(9)) !== 'rgb(13, 14, 15)') throw new Error('disabled: ' + color(span(9)));
        \\// A rule of an adopted sheet edited through its declaration block
        \\// (CSSStyleDeclaration's owner rule: the sheet's contents change).
        \\const imported = new CSSStyleSheet();
        \\imported.replaceSync('.inner span { color: rgb(22, 23, 24) }');
        \\document.getElementById('host10').shadowRoot.adoptedStyleSheets = [imported];
        \\if (color(span(10)) !== 'rgb(22, 23, 24)') throw new Error('second adopted: ' + color(span(10)));
        \\imported.cssRules[0].style.color = 'rgb(25, 26, 27)';
        \\if (color(span(10)) !== 'rgb(25, 26, 27)') throw new Error('adopted rule edit: ' + color(span(10)));
    );
}

test "a sheet edited in place, a constructed sheet replaced and a sheet's media or disabled flag changed are seen by the next read" {
    try helpers.onFreshThread(editsAreSeen);
}

fn propertyRuleAfterNoneIsSeen() !void {
    const page = try openScopedSheets();
    defer page.close();
    // The lookup found no registration under these sheets; an @property
    // rule then added - to the document's sheet, and in a new shadow tree's
    // sheet - registers its property (its initial value applies).
    try expectChecks(page,
        \\const span = document.getElementById('host2').shadowRoot.querySelector('span');
        \\if (getComputedStyle(span).getPropertyValue('--reg') !== '') throw new Error('before: ' + getComputedStyle(span).getPropertyValue('--reg'));
        \\document.styleSheets[0].insertRule('@property --reg { syntax: "<length>"; inherits: true; initial-value: 4px }', 0);
        \\if (getComputedStyle(span).getPropertyValue('--reg') !== '4px') throw new Error('document @property: ' + getComputedStyle(span).getPropertyValue('--reg'));
        \\const host = document.createElement('div');
        \\host.attachShadow({ mode: 'open' }).innerHTML = '<style>@property --shadow-reg { syntax: "<color>"; inherits: false; initial-value: rgb(1, 1, 1) }</style><b>b</b>';
        \\document.body.append(host);
        \\if (getComputedStyle(span).getPropertyValue('--shadow-reg') !== 'rgb(1, 1, 1)') throw new Error('shadow @property: ' + getComputedStyle(span).getPropertyValue('--shadow-reg'));
    );
}

test "an @property rule added after the registry lookup found none registers its property" {
    try helpers.onFreshThread(propertyRuleAfterNoneIsSeen);
}
