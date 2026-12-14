//! GitHub #427 (part of #119): every full-document style update records
//! why it ran and who ran it, in every build (dom.style.engine.update_counts).
//!
//! HTML update the rendering 16.2.1's "recalculate styles" (engine.
//! recalculateStyles) walks the whole document only when a style input of
//! the whole document moved since the last update - the style tree version
//! less the changes the invalidation handled, the generation, the slot
//! version, the five singletons, the sheets version - and otherwise only
//! the subtrees a handled change marked. These tests make each input move
//! and read the counts: the cause, the caller (a forced geometry read, or
//! the rendering update's step 16), and that a clean read or a handled
//! change counts no full update. A generation move counts under the site
//! that moved it, never as `generation_other` (the [ruling walk2-1]
//! condition: no site missed).
const std = @import("std");
const testing = std.testing;
const runtime = @import("runtime");
const dom = @import("dom");
const helpers = @import("edges_node_holders_helpers.zig");

const update_counts = dom.style.engine.update_counts;
const Counts = update_counts.Counts;

fn documentOf(page: helpers.Page) *runtime.Instance {
    return page.browser.current_context.?.document_instance.?;
}

fn countsOf(page: helpers.Page) !Counts {
    return dom.style.engine.styleUpdateCounts(documentOf(page)) orelse error.NoRareStyleState;
}

fn full(counts: Counts, caller: update_counts.Caller) u32 {
    return counts.full[@backingInt(caller)];
}

fn marked(counts: Counts, caller: update_counts.Caller) u32 {
    return counts.marked[@backingInt(caller)];
}

/// `source`, then one forced read; the counts it added: the full updates by
/// a forced read and their causes, and the marked ones.
const Step = struct {
    full: u32,
    marked: u32,
    counts: Counts,

    fn cause(self: Step, which: update_counts.Cause) u32 {
        return self.counts.of(.forced_read, which);
    }
};

fn readAfter(page: helpers.Page, source: []const u8) !Step {
    const before = try countsOf(page);
    try page.run(source);
    try page.run("document.getElementById('probe').clientHeight;");
    const after = try countsOf(page);
    var delta: Counts = .{};
    for (0..2) |c| {
        delta.full[c] = after.full[c] - before.full[c];
        delta.marked[c] = after.marked[c] - before.marked[c];
        for (0..update_counts.cause_count) |k| delta.causes[c][k] = after.causes[c][k] - before.causes[c][k];
    }
    return .{ .full = full(delta, .forced_read), .marked = marked(delta, .forced_read), .counts = delta };
}

/// A page whose sheet declares a transition (so a geometry read updates
/// style), a class rule, a focusable input, a dialog and a <base>.
fn openPage() !helpers.Page {
    const page = try helpers.Page.open();
    errdefer page.close();
    try page.run(
        \\document.head.innerHTML = '<base id="base"><style>.box { color: rgb(1, 2, 3); transition: opacity 0.2s } .box.on { color: rgb(4, 5, 6) } input:focus { color: rgb(7, 8, 9) }</style>';
        \\let html = '<div class="box" id="box">';
        \\for (let i = 0; i < 50; i++) html += '<p><span>s' + i + '</span></p>';
        \\document.body.innerHTML = html + '</div><input id="field"><dialog id="dialog">d</dialog><div id="probe">p</div>';
    );
    return page;
}

fn eachInputCountsItsCause() !void {
    const page = try openPage();
    defer page.close();

    // The first update walks the document: no update had run.
    try page.run("document.getElementById('probe').clientHeight;");
    const first = try countsOf(page);
    try testing.expectEqual(@as(u32, 1), full(first, .forced_read));
    try testing.expectEqual(@as(u32, 1), first.of(.forced_read, .first));

    // A clean read counts nothing.
    const clean = try readAfter(page, "");
    try testing.expectEqual(@as(u32, 0), clean.full);
    try testing.expectEqual(@as(u32, 0), clean.marked);

    // A class change the invalidation handles: a marked update, no full one.
    const class = try readAfter(page, "document.getElementById('box').classList.add('on');");
    try testing.expectEqual(@as(u32, 0), class.full);
    try testing.expectEqual(@as(u32, 1), class.marked);

    // A <base href> change reaches the whole document (invalidation.zig
    // readersOf): the style tree version.
    const tree = try readAfter(page, "document.getElementById('base').setAttribute('href', 'about:blank#walk2');");
    try testing.expectEqual(@as(u32, 1), tree.full);
    try testing.expectEqual(@as(u32, 1), tree.cause(.tree));

    // A script registration moves the generation (registerProperty).
    const registered = try readAfter(page, "CSS.registerProperty({ name: '--walk2', syntax: '<length>', initialValue: '0px', inherits: false });");
    try testing.expectEqual(@as(u32, 1), registered.full);
    try testing.expectEqual(@as(u32, 1), registered.cause(.registered_property));

    // A sheet with a rule whose subject names nothing (`*`): the sheets
    // version, and a rebuild that keys every style again.
    const sheet = try readAfter(page, "const s = document.createElement('style'); s.textContent = '* { outline-color: rgb(1, 1, 1) }'; document.head.append(s);");
    try testing.expectEqual(@as(u32, 1), sheet.full);
    try testing.expectEqual(@as(u32, 1), sheet.cause(.sheets));
    try testing.expectEqual(@as(u32, 1), sheet.cause(.sheets_rebuilt));

    // The focused element is a singleton of every key.
    const focus = try readAfter(page, "document.getElementById('field').focus();");
    try testing.expectEqual(@as(u32, 1), focus.full);
    try testing.expectEqual(@as(u32, 1), focus.cause(.focus));

    // The top layer's revision (observeTopLayer).
    const modal = try readAfter(page, "document.getElementById('dialog').showModal();");
    try testing.expectEqual(@as(u32, 1), modal.full);
    try testing.expectEqual(@as(u32, 1), modal.cause(.top_layer));

    // Every generation move named its site.
    const last = try countsOf(page);
    try testing.expectEqual(@as(u32, 0), last.of(.forced_read, .generation_other));
    try testing.expectEqual(@as(u32, 0), last.of(.rendering, .generation_other));
    // Only forced reads ran these updates, and each took some time.
    try testing.expectEqual(@as(u32, 0), full(last, .rendering));
    try testing.expect(last.full_ns[@backingInt(update_counts.Caller.forced_read)] > 0);
}

test "a full style update counts each input that moved, and a clean read or a handled change counts no full update" {
    try helpers.onFreshThread(eachInputCountsItsCause);
}

fn renderingUpdateCountsAsRendering() !void {
    const page = try openPage();
    defer page.close();
    try page.run("document.getElementById('probe').clientHeight;");
    const before = try countsOf(page);
    // An unhandled change, then no read: the next rendering opportunity's
    // step 16 walks the document (a mutation in a document whose gate is
    // open asks for one; the animation frame callback marks its frame).
    try page.run(
        \\document.getElementById('base').setAttribute('href', 'about:blank#frame');
        \\globalThis.frameRan = false;
        \\requestAnimationFrame(() => { globalThis.frameRan = true; });
    );
    var turns: usize = 0;
    while (turns < 200) : (turns += 1) {
        _ = try page.browser.runEventLoopBlocking(20);
        const ran = try page.evaluate("String(globalThis.frameRan)");
        defer testing.allocator.free(ran);
        if (std.mem.eql(u8, ran, "true")) break;
    }
    const after = try countsOf(page);
    try testing.expectEqual(full(before, .rendering) + 1, full(after, .rendering));
    try testing.expectEqual(before.of(.rendering, .tree) + 1, after.of(.rendering, .tree));
    try testing.expectEqual(full(before, .forced_read), full(after, .forced_read));
}

test "the rendering update's step 16 counts its full update as the rendering caller's" {
    try helpers.onFreshThread(renderingUpdateCountsAsRendering);
}

fn sheetContentsChangeIsOneFullUpdate() !void {
    const page = try openPage();
    defer page.close();
    try page.run("document.getElementById('probe').clientHeight;");
    // A rule inserted into the document's sheet: its contents change, and
    // the next read brings the active sheets up to date before it reads the
    // inputs - one full update, its cause the sheet - rather than a marked
    // update whose first resolution rebuilt them and moved the generation
    // under the walk (the nytimes.com census: census3-4134da95e).
    const inserted = try readAfter(page, "document.styleSheets[0].insertRule('#probe { color: rgb(2, 2, 2) }', 1);");
    try testing.expectEqual(@as(u32, 1), inserted.full);
    try testing.expectEqual(@as(u32, 0), inserted.marked);
    try testing.expectEqual(@as(u32, 1), inserted.cause(.sheets_rebuilt));
    // Nothing is left for the next read.
    const after = try readAfter(page, "if (getComputedStyle(document.getElementById('probe')).color !== 'rgb(2, 2, 2)') throw new Error('probe: ' + getComputedStyle(document.getElementById('probe')).color);");
    try testing.expectEqual(@as(u32, 0), after.full);
    try testing.expectEqual(@as(u32, 0), after.marked);
}

test "a change to a document sheet's rules makes the next read one full update, not a marked one the rebuild turns full" {
    try helpers.onFreshThread(sheetContentsChangeIsOneFullUpdate);
}

fn generationOf(page: helpers.Page) !u64 {
    const engine = dom.style.engine.engineOf(documentOf(page)) orelse return error.NoStyleEngine;
    return engine.generation;
}

fn inactiveSheetChangeMovesNoGeneration() !void {
    const page = try openPage();
    defer page.close();
    // A second sheet, disabled: outside the active set.
    try page.run(
        \\const off = document.createElement('style');
        \\off.textContent = '.none { color: rgb(3, 3, 3) }';
        \\document.head.append(off);
        \\off.sheet.disabled = true;
        \\document.getElementById('probe').clientHeight;
    );
    const generation = try generationOf(page);
    // A rule inserted into it changes no style: the rebuild before the read
    // finds the same active sheets, and moves no generation.
    const changed = try readAfter(page, "document.styleSheets[1].insertRule('#probe { color: rgb(4, 4, 4) }', 0);");
    try testing.expectEqual(@as(u32, 0), changed.full);
    try testing.expectEqual(generation, try generationOf(page));
}

test "a change to a sheet outside the active set moves no style generation" {
    try helpers.onFreshThread(inactiveSheetChangeMovesNoGeneration);
}

fn manyRuleChangesOneRebuild() !void {
    const page = try openPage();
    defer page.close();
    try page.run("document.getElementById('probe').clientHeight;");
    const generation = try generationOf(page);
    // Fifty rules inserted in one task, then one read: one rebuild, one full
    // update.
    const step = try readAfter(page, "for (let i = 0; i < 50; i++) document.styleSheets[0].insertRule('.walk2r' + i + ' { color: rgb(' + i + ', 0, 0) }', 0);");
    try testing.expectEqual(@as(u32, 1), step.full);
    try testing.expectEqual(@as(u32, 0), step.marked);
    try testing.expectEqual(generation + 1, try generationOf(page));
}

test "fifty rule insertions in one task, then one read, rebuild the active sheets once" {
    try helpers.onFreshThread(manyRuleChangesOneRebuild);
}
