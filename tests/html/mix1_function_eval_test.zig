//! CSS Mixins 1 §3-4: evaluating a <dashed-function> - "replace a dashed
//! function", "evaluate a custom function" and "resolve function styles":
//! arguments substituted in the calling context, parameters (typed,
//! defaulted), local variables and the result descriptor resolved on a
//! hypothetical child element, var() looking through the call stack,
//! cycles giving the guaranteed-invalid value, conditional rules in the
//! body, tree-scoped and layered definitions.
const std = @import("std");
const Browser = @import("browser").Browser;

fn exercise(comptime html: []const u8, comptime source: []const u8, expected: []const u8) !void {
    const browser = try Browser.init(std.testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    try browser.navigateWithOptions("https://mix1.test/", .window, .{ .skip_load = true });
    const context = browser.current_context orelse return error.NoContext;
    try context.loadHTML("<!doctype html>" ++ html, .{ .base_url = "https://mix1.test/" });
    const text = try context.evaluateScriptToString(source, std.testing.allocator);
    defer std.testing.allocator.free(text);
    try std.testing.expectEqualStrings(expected, text);
}

fn fresh(comptime html: []const u8, comptime source: []const u8, expected: []const u8) !void {
    const Run = struct {
        fn run(want: []const u8, result: *?anyerror) void {
            exercise(html, source, want) catch |err| {
                result.* = err;
            };
        }
    };
    var result: ?anyerror = null;
    const thread = try std.Thread.spawn(.{}, Run.run, .{ expected, &result });
    thread.join();
    if (result) |err| return err;
}

/// `css` styles `<div id=parent><div id=target>`; the result is a JSON
/// array of the target's computed values of `names`.
fn computed(comptime css: []const u8, comptime names: []const u8, expected: []const u8) !void {
    return fresh("<style>" ++ css ++ "</style><div id=parent><div id=target></div></div>",
        \\const cs = getComputedStyle(document.getElementById('target'));
        \\JSON.stringify(
    ++ names ++
        \\.map(n => cs.getPropertyValue(n)));
    , expected);
}

test "a literal result is the call's value; a missing result descriptor is the guaranteed-invalid value" {
    try computed(
        \\@function --lit() { result: 12px; }
        \\@function --none() { --x: 1px; }
        \\@function --empty() { result: ; }
        \\@function --last() { result: 1px; result: 3.14; }
        \\#target { --a: --lit(); --b: --none(); --c: [--empty()]; --d: --last(); --e: --undefined(); }
    , "['--a','--b','--c','--d','--e']", "[\"12px\",\"\",\"[]\",\"3.14\",\"\"]");
}

test "a typed return type computes the result; a mismatch is the guaranteed-invalid value" {
    try computed(
        \\@function --len() returns <length> { result: calc(1px + 1px); }
        \\@function --bad() returns <length> { result: red; }
        \\@function --kw() returns <length> { result: initial; }
        \\@function --any() { result: inherit; }
        \\#target { --a: --len(); --b: --bad(); --c: --kw(); --d: [--any()]; width: --len(); }
    , "['--a','--b','--c','--d','width']", "[\"2px\",\"\",\"\",\"[inherit]\",\"2px\"]");
}

test "parameters take their arguments, then their defaults; too many arguments and a missing one invalidate the call" {
    try computed(
        \\@function --add(--a, --b: 10) returns <number> { result: calc(var(--a) + var(--b)); }
        \\@function --pair(--x, --y) { result: var(--x) var(--y); }
        \\#target { --one: --add(1, 2); --two: --add(5); --three: --add(1, 2, 3); --four: --pair(1);
        \\  --five: --pair({ 1, 2 }, 3); --six: --add(1, red); }
    , "['--one','--two','--three','--four','--five','--six']", "[\"3\",\"15\",\"\",\"\",\"1, 2 3\",\"\"]");
}

test "typed parameters compute their arguments, and a mismatch falls back to the default" {
    try computed(
        \\@function --t(--x <length>: 3px) { result: var(--x); }
        \\@function --u(--x <length>) { result: [var(--x, NONE)]; }
        \\#target { font-size: 10px; --a: --t(2em); --b: --t(red); --c: --t(); --d: --u(red); --e: --t(calc(1px + 2px)); }
    , "['--a','--b','--c','--d','--e']", "[\"20px\",\"3px\",\"3px\",\"[NONE]\",\"3px\"]");
}

test "defaults may reference any parameter, as the custom properties of one element do" {
    try computed(
        \\@function --refs(--one: calc(var(--two) + var(--three)), --two: 5, --three: calc(var(--two) + 1)) returns <integer> { result: var(--one); }
        \\@function --later(--a <length>: var(--b), --b <length>: 3px) returns <length> { result: var(--a); }
        \\@function --cyclic(--x, --y: var(--z), --z: var(--y)) { result: var(--x, FAIL) var(--y, PASS-y) var(--z, PASS-z); }
        \\#target { --b: 99px; --a1: --refs(); --a2: --later(); --a3: --cyclic(42px); }
    , "['--a1','--a2','--a3']", "[\"11\",\"3px\",\"42px PASS-y PASS-z\"]");
}

test "var() in a body reads a local, then a parameter, then the callers' frames, then the element" {
    try computed(
        \\@function --add-a-b-c(--b, --c) { --c: 300; result: calc(var(--a) + var(--b) + var(--c)); }
        \\@function --outer(--outer-arg) { --outer-local: 2; result: --inner(); }
        \\@function --inner() returns <number> { result: calc(var(--outer-arg) + var(--outer-local)); }
        \\@function --body(--one: 10px, --two: 20px, --three: 30px) returns <length> {
        \\  --one: initial; --two: initial; --three: inherit; --four: inherit;
        \\  result: calc(var(--one) + var(--two) + var(--three) + var(--four)); }
        \\#target { --a: 1; --b: 2; --c: 3; --one: 1px; --two: 2px; --three: 3px; --four: 4px;
        \\  z-index: --add-a-b-c(20, 30); --o: --outer(1); --w: --body(5px); }
    , "['z-index','--o','--w']", "[\"321\",\"3\",\"32px\"]");
}

test "locals cascade, appear in any order, and do not leak out of the call" {
    try computed(
        \\@function --circle(--r) { result: calc(var(--r2) * 2); --r2: calc(var(--r) * var(--r)); }
        \\@function --shadow() { --x: 1px; --x: 2px; result: var(--x); }
        \\#target { --x: OUTER; --a: --circle(3); --b: --shadow(); --c: var(--x); }
    , "['--a','--b','--c']", "[\"calc(calc(3 * 3) * 2)\",\"2px\",\"OUTER\"]");
}

test "cycles: a local, a function calling itself, and a cycle through the element are invalid" {
    try computed(
        \\@function --self() { --x: var(--x); result: var(--x, PASS); }
        \\@function --rec() { result: --rec(); }
        \\@function --unused() { --u: --unused(); result: FAIL; }
        \\@function --global() { result: var(--g); }
        \\@function --bump(--v) returns <integer> { result: calc(var(--v) + 1); }
        \\#target { --a: --self(); --t1: --rec(); --b: var(--t1, PASS); --t2: --unused(); --c: var(--t2, PASS);
        \\  --g: --global(); --t3: --global(); --d: var(--t3, PASS); --early: --bump(1); --e: --bump(var(--early)); }
    , "['--a','--b','--c','--d','--e']", "[\"PASS\",\"PASS\",\"PASS\",\"PASS\",\"3\"]");
}

test "conditional rules in the body apply when their condition holds at the call" {
    try computed(
        \\@function --sup() { result: FAIL; @supports (color: red) { result: PASS; } }
        \\@function --nosup() { result: PASS; @supports (not-a-property: red) { result: FAIL; } }
        \\@function --med() { --size: 16px; @media (width > 0px) { --size: 20px; } result: var(--size); }
        \\@function --early() { @media (width > 0px) { result: 20px; } result: 16px; }
        \\#target { --a: --sup(); --b: --nosup(); --c: --med(); --d: --early(); }
    , "['--a','--b','--c','--d']", "[\"PASS\",\"PASS\",\"20px\",\"16px\"]");
}

test "the stronger cascade layer, then the later rule, defines a name" {
    try computed(
        \\@layer one, two;
        \\@layer two { @function --f() { result: TWO; } }
        \\@layer one { @function --f() { result: ONE; } }
        \\@function --g() { result: FIRST; }
        \\@function --g() { result: SECOND; }
        \\@function --h() { result: UNLAYERED; }
        \\@layer one { @function --h() { result: LAYERED; } }
        \\#target { --a: --f(); --b: --g(); --c: --h(); }
    , "['--a','--b','--c']", "[\"TWO\",\"SECOND\",\"UNLAYERED\"]");
}

test "em in a function uses the property calling context" {
    try fresh(
        \\<style>
        \\@function --em(--x <length>) returns <length> { result: var(--x); }
        \\@function --em-default(--x <length>: 2em) returns <length> { result: var(--x); }
        \\@function --em-result() returns <length> { result: 2em; }
        \\#parent { font-size: 10px; }
        \\#target { border-left-style: solid; font-size: --em-result(); border-left-width: --em(2em); --d: --em-default(); }
        \\</style><div id=parent><div id=target></div></div>
    ,
        \\const cs = getComputedStyle(document.getElementById('target'));
        \\JSON.stringify([cs.fontSize, cs.borderLeftWidth, cs.getPropertyValue('--d')]);
    , "[\"20px\",\"40px\",\"40px\"]");
}

test "a function is looked up in the tree scope of the declaration, and its body in its own" {
    try fresh(
        \\<style>
        \\@function --scoped() { result: OUTER; }
        \\@function --calls() { result: --scoped(); }
        \\</style>
        \\<div id=host></div>
    ,
        \\const host = document.getElementById('host');
        \\const root = host.attachShadow({mode: 'open'});
        \\root.innerHTML = '<style>@function --scoped() { result: SHADOW; } #t { --a: --scoped(); --b: --calls(); }</style><div id=t></div>';
        \\const cs = getComputedStyle(root.getElementById('t'));
        \\JSON.stringify([cs.getPropertyValue('--a'), cs.getPropertyValue('--b')]);
    , "[\"SHADOW\",\"OUTER\"]");
}

test "a function rule added or removed through the CSSOM restyles its callers" {
    try fresh(
        \\<style id=s>#target { --a: --f(); }</style><div id=target></div>
    ,
        \\const target = document.getElementById('target');
        \\const sheet = document.getElementById('s').sheet;
        \\const before = getComputedStyle(target).getPropertyValue('--a');
        \\sheet.insertRule('@function --f() { result: ADDED; }', 0);
        \\const added = getComputedStyle(target).getPropertyValue('--a');
        \\sheet.cssRules[0].cssRules[0].style.result = 'CHANGED';
        \\const changed = getComputedStyle(target).getPropertyValue('--a');
        \\sheet.deleteRule(0);
        \\JSON.stringify([before, added, changed, getComputedStyle(target).getPropertyValue('--a')]);
    , "[\"\",\"ADDED\",\"CHANGED\",\"\"]");
}
