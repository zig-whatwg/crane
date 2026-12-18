//! CSS Mixins 1 §7: the CSSOM of @function - CSSFunctionRule (name,
//! getParameters(), returnType, cssText), CSSFunctionDeclarations and its
//! CSSFunctionDescriptors (result and local variables), the body's
//! conditional rules, and edits through the CSSOM.
const std = @import("std");
const Browser = @import("browser").Browser;

fn exercise(comptime source: []const u8, expected: []const u8) !void {
    const browser = try Browser.init(std.testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    try browser.navigateWithOptions("https://mix1.test/", .window, .{ .skip_load = true });
    const context = browser.current_context orelse return error.NoContext;
    try context.loadHTML("<!doctype html><body><div id='target'></div></body>", .{ .base_url = "https://mix1.test/" });
    const text = try context.evaluateScriptToString(source, std.testing.allocator);
    defer std.testing.allocator.free(text);
    try std.testing.expectEqualStrings(expected, text);
}

fn fresh(comptime source: []const u8, expected: []const u8) !void {
    const Run = struct {
        fn run(want: []const u8, result: *?anyerror) void {
            exercise(source, want) catch |err| {
                result.* = err;
            };
        }
    };
    var result: ?anyerror = null;
    const thread = try std.Thread.spawn(.{}, Run.run, .{ expected, &result });
    thread.join();
    if (result) |err| return err;
}

test "an @function rule is a CSSFunctionRule with its name, parameters and return type" {
    try fresh(
        \\const s = new CSSStyleSheet();
        \\s.replaceSync('@function --f5(--x type(<length> | auto): 10px, --y, --z: red) returns <length>+ { result: 1px; }');
        \\const r = s.cssRules[0];
        \\JSON.stringify([s.cssRules.length, r instanceof CSSFunctionRule, r instanceof CSSGroupingRule, r.type, r.name,
        \\  r.returnType, r.getParameters(), r.parentStyleSheet === s, r.parentRule]);
    , "[1,true,true,0,\"--f5\",\"<length>+\",[{\"name\":\"--x\",\"type\":\"<length> | auto\",\"defaultValue\":\"10px\"},{\"name\":\"--y\",\"type\":\"*\"},{\"name\":\"--z\",\"type\":\"*\",\"defaultValue\":\"red\"}],true,null]");
}

test "getParameters() leaves out defaultValue when a parameter has none, and returnType is * when untyped" {
    try fresh(
        \\const s = new CSSStyleSheet();
        \\s.replaceSync('@function --f0() {} @function --f1(--x) {} @function --f3() returns type(*) {}');
        \\JSON.stringify([s.cssRules[0].getParameters(), s.cssRules[1].getParameters(),
        \\  'defaultValue' in s.cssRules[1].getParameters()[0], s.cssRules[0].returnType, s.cssRules[2].returnType]);
    , "[[],[{\"name\":\"--x\",\"type\":\"*\"}],false,\"*\",\"*\"]");
}

test "invalid preludes drop the rule" {
    try fresh(
        \\const s = new CSSStyleSheet();
        \\s.replaceSync('@function --a () {} @function foo() {} @function --b(--x <length>: 1deg) {} @function --c(--x, --x) {} @function --d(--x) returns {} @function --e(--x);');
        \\String(s.cssRules.length);
    , "0");
}

test "declarations are wrapped in CSSFunctionDeclarations runs around nested conditional rules" {
    try fresh(
        \\const s = new CSSStyleSheet();
        \\s.replaceSync('@function --bar() { --x: 42; result: var(--y); @media (width > 1000px) { result: 1px; } --y: var(--x); }');
        \\const r = s.cssRules[0];
        \\const kids = Array.from(r.cssRules);
        \\JSON.stringify([kids.map(k => k.constructor.name), kids[0].style instanceof CSSFunctionDescriptors,
        \\  kids[0].style.cssText, kids[1].cssRules[0] instanceof CSSFunctionDeclarations, kids[1].cssRules[0].style.result,
        \\  kids[2].style.getPropertyValue('--y'), kids[0].parentRule === r, kids[0].style.parentRule === kids[0],
        \\  kids[0].style === kids[0].style, kids[0].type]);
    , "[[\"CSSFunctionDeclarations\",\"CSSMediaRule\",\"CSSFunctionDeclarations\"],true,\"--x: 42; result: var(--y);\",true,\"1px\",\"var(--x)\",true,true,true,0]");
}

test "only result and custom properties are descriptors; !important invalidates a declaration" {
    try fresh(
        \\const s = new CSSStyleSheet();
        \\s.replaceSync('@function --foo() { --x: 1px; syntax: "<length>"; --y: 2px; color: red; unknown: unknown; result: 3px; --x: 2px !important; result: 4px !important; }');
        \\const d = s.cssRules[0].cssRules[0].style;
        \\JSON.stringify([d.length, d.item(0), d.item(1), d.item(2), Array.from(d), d.cssText, d.getPropertyValue('--x'),
        \\  d.result, d.getPropertyValue('result'), d.getPropertyValue('color'), d.getPropertyPriority('result')]);
    , "[3,\"--x\",\"--y\",\"result\",[\"--x\",\"--y\",\"result\"],\"--x: 1px; --y: 2px; result: 3px;\",\"1px\",\"3px\",\"3px\",\"\",\"\"]");
}

test "a repeated descriptor keeps the last declaration" {
    try fresh(
        \\const s = new CSSStyleSheet();
        \\s.replaceSync('@function --foo() { result: 10px; --x: 1px; result: 20px; --x: 3px; }');
        \\const d = s.cssRules[0].cssRules[0].style;
        \\JSON.stringify([d.result, d.getPropertyValue('--x'), d.cssText, s.cssRules[0].cssText]);
    , "[\"20px\",\"3px\",\"result: 20px; --x: 3px;\",\"@function --foo() { result: 20px; --x: 3px; }\"]");
}

test "the descriptors are editable through the CSSOM within the same grammar" {
    try fresh(
        \\const s = new CSSStyleSheet();
        \\s.replaceSync('@function --foo() { --x: 1px; }');
        \\const r = s.cssRules[0];
        \\const d = r.cssRules[0].style;
        \\d.cssText = '--x: 1px; color: red; result: 3px; --y: 2px; result: 5px !important;';
        \\const a = [d.length, d.cssText];
        \\d.result = '7px';
        \\d.setProperty('color', 'blue');
        \\d.setProperty('--z', '9px');
        \\d.setProperty('--w', '1px', 'important');
        \\d.setProperty('RESULT', '8px');
        \\const b = [d.cssText, d.result];
        \\d.result = null;
        \\const c = [d.cssText, d.result];
        \\d.removeProperty('--x');
        \\r.cssRules[0].style = '--q: 4px';
        \\JSON.stringify([a, b, c, d.cssText, r.cssText]);
    , "[[3,\"--x: 1px; result: 3px; --y: 2px;\"],[\"--x: 1px; result: 8px; --y: 2px; --z: 9px;\",\"8px\"],[\"--x: 1px; --y: 2px; --z: 9px;\",\"\"],\"--q: 4px;\",\"@function --foo() { --q: 4px; }\"]");
}

test "cssText serializes the rule and its body" {
    try fresh(
        \\const texts = ['@function --empty() { }', '@function --ret-length() returns <length> { }',
        \\  '@function --ret-length-auto() returns type(<length> | auto) { }', '@function --param-typed-default(--x <length>: 10px) { }',
        \\  '@function --param-multi-mixed(--x: 10px, --y, --z <length>) { }', '@function --body-locals() { --x: 1px; --y: 2px; result: 10px; }',
        \\  '@function --param-type-fn-uni(--x type(*)) { }', '@function --escaped-\\9 -tab(--param-\\9 -tab) { --local-\\9 -tab: 1px; }',
        \\  '@function --identy(--a I\\ dent) returns type(I\\ dent) { }',
        \\  '@function --cond() { @supports (width: 1px) { result: 1px; } result: 2px; }'];
        \\JSON.stringify(texts.map(t => { const s = new CSSStyleSheet(); s.replaceSync(t); return s.cssRules[0]?.cssText; }));
    , "[\"@function --empty() { }\",\"@function --ret-length() returns <length> { }\",\"@function --ret-length-auto() returns type(<length> | auto) { }\",\"@function --param-typed-default(--x <length>: 10px) { }\",\"@function --param-multi-mixed(--x: 10px, --y, --z <length>) { }\",\"@function --body-locals() { --x: 1px; --y: 2px; result: 10px; }\",\"@function --param-type-fn-uni(--x) { }\",\"@function --escaped-\\\\9 -tab(--param-\\\\9 -tab) { --local-\\\\9 -tab: 1px; }\",\"@function --identy(--a I\\\\ dent) returns I\\\\ dent { }\",\"@function --cond() { @supports (width: 1px) {\\n  result: 1px;\\n} result: 2px; }\"]");
}

test "the body keeps conditional rules only, and their bodies the same descriptors" {
    try fresh(
        \\const s = new CSSStyleSheet();
        \\s.replaceSync('@function --foo() { div { color: red } @layer x { result: 1px; } @container (width > 0px) { --x: 1px; span {} @supports (color: red) { result: 2px !important; result: 3px; color: red; } } @function --inner() {} result: 4px; }');
        \\const r = s.cssRules[0];
        \\const c = r.cssRules[0];
        \\JSON.stringify([Array.from(r.cssRules).map(k => k.constructor.name), Array.from(c.cssRules).map(k => k.constructor.name),
        \\  c.cssRules[1].cssRules[0].style.cssText, r.cssRules[1].style.cssText]);
    , "[[\"CSSContainerRule\",\"CSSFunctionDeclarations\"],[\"CSSFunctionDeclarations\",\"CSSSupportsRule\"],\"result: 3px;\",\"result: 4px;\"]");
}

test "@function stands where name-defining rules stand, never inside a style rule" {
    try fresh(
        \\const s = new CSSStyleSheet();
        \\s.replaceSync('@media all { @function --a() {} } @layer l { @function --b() {} } div { @function --c() {} color: red; }');
        \\JSON.stringify([s.cssRules[0].cssRules[0]?.constructor.name, s.cssRules[1].cssRules[0]?.constructor.name, s.cssRules[2].cssRules.length, s.cssRules[2].style.color]);
    , "[\"CSSFunctionRule\",\"CSSFunctionRule\",0,\"red\"]");
}

test "insertRule() and deleteRule() edit the body" {
    try fresh(
        \\const s = new CSSStyleSheet();
        \\s.replaceSync('@function --foo() { result: 1px; }');
        \\const r = s.cssRules[0];
        \\const i = r.insertRule('@media (width > 0px) { result: 2px; }', 1);
        \\let style = 'none';
        \\try { r.insertRule('div { color: red }', 0); } catch (e) { style = e.name; }
        \\const j = r.insertRule('--x: 3px; result: 4px; color: red', 0);
        \\const kinds = Array.from(r.cssRules).map(k => k.constructor.name);
        \\const text = r.cssRules[0].cssText + '|' + r.cssRules[2].cssRules[0].cssText;
        \\r.deleteRule(0);
        \\JSON.stringify([i, style, j, kinds, text, r.cssRules.length, r.cssRules[0].style.result]);
    , "[1,\"HierarchyRequestError\",0,[\"CSSFunctionDeclarations\",\"CSSFunctionDeclarations\",\"CSSMediaRule\"],\"--x: 3px; result: 4px;|result: 2px;\",2,\"1px\"]");
}
