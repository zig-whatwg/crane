//! CSS Mixins 1 §3.1 "evaluate a custom function" through the cascade: a
//! <dashed-function> in a declaration's value is replaced by the value of
//! the function it names, its arguments substituted first, its parameters,
//! locals and result resolved on a hypothetical child of the element, its
//! cycles giving the guaranteed-invalid value. The functions come from a
//! test lookup standing in for the style engine's tree-scoped one.
const std = @import("std");
const css = @import("css");
const testing = std.testing;
const Allocator = std.mem.Allocator;
const DeclarationBlock = css.declarations.DeclarationBlock;
const Definition = css.custom_functions.Definition;

/// Definitions by name, the last added winning, each with its body's
/// declaration runs (one string a run).
const Fixture = struct {
    entries: std.ArrayList(Entry) = .empty,
    finds: usize = 0,

    const Entry = struct {
        definition: *Definition,
        blocks: []DeclarationBlock,
    };

    fn deinit(self: *Fixture) void {
        for (self.entries.items) |entry| {
            for (entry.blocks) |*block| block.deinit();
            testing.allocator.free(entry.blocks);
            entry.definition.unref();
        }
        self.entries.deinit(testing.allocator);
    }

    fn add(self: *Fixture, prelude: []const u8, runs: []const []const u8) !void {
        const options: css.properties.ParseOptions = .{ .allocator = testing.allocator };
        const definition = (try Definition.parse(options, prelude)) orelse return error.InvalidPrelude;
        errdefer definition.unref();
        const blocks = try testing.allocator.alloc(DeclarationBlock, runs.len);
        var made: usize = 0;
        errdefer {
            for (blocks[0..made]) |*block| block.deinit();
            testing.allocator.free(blocks);
        }
        for (runs, blocks) |run, *block| {
            block.* = try DeclarationBlock.parseInContext(options, run, .function);
            made += 1;
        }
        try self.entries.append(testing.allocator, .{ .definition = definition, .blocks = blocks });
    }

    fn find(context: *anyopaque, allocator: Allocator, _: u64, name: []const u8) Allocator.Error!?css.custom_functions.Function {
        const self: *Fixture = @ptrCast(@alignCast(context));
        self.finds += 1;
        var i = self.entries.items.len;
        while (i > 0) {
            i -= 1;
            const entry = self.entries.items[i];
            if (!std.mem.eql(u8, entry.definition.name, name)) continue;
            const body = try allocator.alloc(*const DeclarationBlock, entry.blocks.len);
            for (entry.blocks, body) |*block, *slot| slot.* = block;
            return .{ .definition = entry.definition, .body = body };
        }
        return null;
    }

    fn lookup(self: *Fixture) css.substitution.FunctionLookup {
        return .{ .context = self, .find = find };
    }

    fn style(self: *Fixture, parent: ?*const css.cascade.ComputedStyle, text: []const u8) !*css.cascade.ComputedStyle {
        var block = try DeclarationBlock.parse(.{ .allocator = testing.allocator }, text);
        defer block.deinit();
        return css.cascade.cascade(.{
            .allocator = testing.allocator,
            .parent = parent,
            .is_root = parent == null,
            .custom_functions = self.lookup(),
        }, &.{.{ .block = &block, .source = .{ .origin = .author } }});
    }
};

fn expectCustom(style: *const css.cascade.ComputedStyle, name: []const u8, expected: ?[]const u8) !void {
    const value = style.customValue(name);
    if (expected) |text| {
        const got = value orelse {
            std.debug.print("{s}: expected '{s}', got the guaranteed-invalid value\n", .{ name, text });
            return error.TestExpectedEqual;
        };
        if (!std.mem.eql(u8, got.bytes, text)) std.debug.print("{s}: expected '{s}', got '{s}'\n", .{ name, text, got.bytes });
        try testing.expectEqualStrings(text, got.bytes);
    } else if (value) |got| {
        std.debug.print("{s}: expected the guaranteed-invalid value, got '{s}'\n", .{ name, got.bytes });
        return error.TestExpectedEqual;
    }
}

fn expectResolved(style: *const css.cascade.ComputedStyle, longhand: css.properties.Longhand, expected: []const u8) !void {
    var out: std.ArrayList(u8) = .empty;
    defer out.deinit(testing.allocator);
    try style.serializeResolved(longhand, &out, testing.allocator);
    try testing.expectEqualStrings(expected, out.items);
}

test "a literal result replaces the call; no result or no function is the guaranteed-invalid value" {
    var fixture: Fixture = .{};
    defer fixture.deinit();
    try fixture.add("--lit()", &.{"result: 12px"});
    try fixture.add("--none()", &.{"--x: 1px"});
    try fixture.add("--empty()", &.{"result: ;"});
    try fixture.add("--last()", &.{ "result: 1px", "result: 3.14" });
    const style = try fixture.style(null, "--a: --lit(); --b: --none(); --c: [--empty()]; --d: --last(); --e: --undefined(); --f: a --lit() b");
    defer style.destroy();
    try expectCustom(style, "--a", "12px");
    try expectCustom(style, "--b", null);
    try expectCustom(style, "--c", "[]");
    try expectCustom(style, "--d", "3.14");
    try expectCustom(style, "--e", null);
    try expectCustom(style, "--f", "a 12px b");
}

test "a typed return computes the result, and a mismatch or a CSS-wide keyword is invalid" {
    var fixture: Fixture = .{};
    defer fixture.deinit();
    try fixture.add("--len() returns <length>", &.{"result: calc(1px + 1px)"});
    try fixture.add("--bad() returns <length>", &.{"result: red"});
    try fixture.add("--kw() returns <length>", &.{"result: initial"});
    try fixture.add("--any()", &.{"result: inherit"});
    const style = try fixture.style(null, "--a: --len(); --b: --bad(); --c: --kw(); --d: [--any()]; width: --len()");
    defer style.destroy();
    try expectCustom(style, "--a", "2px");
    try expectCustom(style, "--b", null);
    try expectCustom(style, "--c", null);
    try expectCustom(style, "--d", "[inherit]");
    try expectResolved(style, .width, "2px");
}

test "arguments, defaults, too many arguments and a missing one without a default" {
    var fixture: Fixture = .{};
    defer fixture.deinit();
    try fixture.add("--add(--a, --b: 10) returns <number>", &.{"result: calc(var(--a) + var(--b))"});
    try fixture.add("--pair(--x, --y)", &.{"result: var(--x) var(--y)"});
    const style = try fixture.style(null, "--one: --add(1, 2); --two: --add(5); --three: --add(1, 2, 3); --four: --pair(1); --five: --pair({ 1, 2 }, 3); --six: --add(1, red); --seven: --pair(var(--one), x)");
    defer style.destroy();
    try expectCustom(style, "--one", "3");
    try expectCustom(style, "--two", "15");
    try expectCustom(style, "--three", null);
    try expectCustom(style, "--four", null);
    try expectCustom(style, "--five", "1, 2 3");
    try expectCustom(style, "--six", null);
    try expectCustom(style, "--seven", "3 x");
}

test "typed parameters compute their argument, falling back to the default on a mismatch" {
    var fixture: Fixture = .{};
    defer fixture.deinit();
    try fixture.add("--t(--x <length>: 3px)", &.{"result: var(--x)"});
    try fixture.add("--u(--x <length>)", &.{"result: [var(--x, NONE)]"});
    const style = try fixture.style(null, "font-size: 10px; --a: --t(2em); --b: --t(red); --c: --t(); --d: --u(red); --e: --t(calc(1px + 2px))");
    defer style.destroy();
    try expectCustom(style, "--a", "20px");
    try expectCustom(style, "--b", "3px");
    try expectCustom(style, "--c", "3px");
    try expectCustom(style, "--d", "[NONE]");
    try expectCustom(style, "--e", "3px");
}

test "defaults reference any parameter, in any order, and cyclic ones are invalid" {
    var fixture: Fixture = .{};
    defer fixture.deinit();
    try fixture.add("--refs(--one: calc(var(--two) + var(--three)), --two: 5, --three: calc(var(--two) + 1)) returns <integer>", &.{"result: var(--one)"});
    try fixture.add("--later(--a <length>: var(--b), --b <length>: 3px) returns <length>", &.{"result: var(--a)"});
    try fixture.add("--cyclic(--x, --y: var(--z), --z: var(--y))", &.{"result: var(--x, FAIL) var(--y, PASS-y) var(--z, PASS-z)"});
    try fixture.add("--self(--a: var(--a))", &.{"result: [var(--a, NONE)]"});
    const style = try fixture.style(null, "--b: 99px; --a: 99px; --a1: --refs(); --a2: --later(); --a3: --cyclic(42px); --a4: --self()");
    defer style.destroy();
    try expectCustom(style, "--a1", "11");
    try expectCustom(style, "--a2", "3px");
    try expectCustom(style, "--a3", "42px PASS-y PASS-z");
    try expectCustom(style, "--a4", "[NONE]");
}

test "var() reads a local, a parameter, the callers' frames, then the element" {
    var fixture: Fixture = .{};
    defer fixture.deinit();
    try fixture.add("--add-a-b-c(--b, --c)", &.{"--c: 300; result: calc(var(--a) + var(--b) + var(--c))"});
    try fixture.add("--outer(--outer-arg)", &.{"--outer-local: 2; result: --inner()"});
    try fixture.add("--inner() returns <number>", &.{"result: calc(var(--outer-arg) + var(--outer-local))"});
    try fixture.add("--body(--one: 10px, --two: 20px, --three: 30px) returns <length>", &.{"--one: initial; --two: initial; --three: inherit; --four: inherit; result: calc(var(--one) + var(--two) + var(--three) + var(--four))"});
    const style = try fixture.style(null, "--a: 1; --b: 2; --c: 3; --one: 1px; --two: 2px; --three: 3px; --four: 4px; z-index: --add-a-b-c(20, 30); --o: --outer(1); --w: --body(5px)");
    defer style.destroy();
    try expectResolved(style, .z_index, "321");
    try expectCustom(style, "--o", "3");
    try expectCustom(style, "--w", "32px");
}

test "locals cascade, come in any order, and stay inside the call" {
    var fixture: Fixture = .{};
    defer fixture.deinit();
    try fixture.add("--circle(--r)", &.{"result: calc(var(--r2) * 2); --r2: calc(var(--r) * var(--r))"});
    try fixture.add("--shadow()", &.{ "--x: 1px", "--x: 2px; result: var(--x)" });
    const style = try fixture.style(null, "--x: OUTER; --a: --circle(3); --b: --shadow(); --c: var(--x)");
    defer style.destroy();
    try expectCustom(style, "--a", "calc(calc(3 * 3) * 2)");
    try expectCustom(style, "--b", "2px");
    try expectCustom(style, "--c", "OUTER");
}

test "cycles through locals, calls and the element are the guaranteed-invalid value" {
    var fixture: Fixture = .{};
    defer fixture.deinit();
    try fixture.add("--self()", &.{"--x: var(--x); result: var(--x, PASS)"});
    try fixture.add("--rec()", &.{"result: --rec()"});
    try fixture.add("--unused()", &.{"--u: --unused(); result: FAIL"});
    try fixture.add("--global()", &.{"result: var(--g)"});
    try fixture.add("--bump(--v) returns <integer>", &.{"result: calc(var(--v) + 1)"});
    try fixture.add("--f()", &.{"result: --g()"});
    try fixture.add("--g()", &.{"result: --f()"});
    const style = try fixture.style(null, "--a: --self(); --t1: --rec(); --b: var(--t1, PASS); --t2: --unused(); --c: var(--t2, PASS); --g: --global(); --t3: --global(); --d: var(--t3, PASS); --early: --bump(1); --e: --bump(var(--early)); --cyclic: --bump(var(--cyclic)); --t4: --f(); --h: var(--t4, PASS)");
    defer style.destroy();
    try expectCustom(style, "--a", "PASS");
    try expectCustom(style, "--b", "PASS");
    try expectCustom(style, "--c", "PASS");
    try expectCustom(style, "--d", "PASS");
    try expectCustom(style, "--e", "3");
    try expectCustom(style, "--cyclic", null);
    try expectCustom(style, "--h", "PASS");
}

test "keywords on locals: initial is the parameter's value, inherit the caller's, others invalid" {
    var fixture: Fixture = .{};
    defer fixture.deinit();
    try fixture.add("--k(--p: PARAM)", &.{"--p: initial; --q: inherit; --r: initial; --s: unset; result: var(--p) var(--q) [var(--r, NONE)] [var(--s, NONE)]"});
    try fixture.add("--ret()", &.{"result: initial"});
    try fixture.add("--use(--x: ARG)", &.{"--x: --ret(); result: var(--x)"});
    const style = try fixture.style(null, "--q: CALLER; --a: --k(); --b: --use()");
    defer style.destroy();
    try expectCustom(style, "--a", "PARAM CALLER [NONE] [NONE]");
    try expectCustom(style, "--b", "ARG");
}

test "the parent's custom properties reach a function called on the child" {
    var fixture: Fixture = .{};
    defer fixture.deinit();
    try fixture.add("--double() returns <number>", &.{"result: calc(var(--z) * 2)"});
    const parent = try fixture.style(null, "--z: 3");
    defer parent.destroy();
    const child = try fixture.style(parent, "--d: --double(); z-index: --double()");
    defer child.destroy();
    try expectCustom(child, "--d", "6");
    try expectResolved(child, .z_index, "6");
}

test "em in a typed value follows the property the function is called in" {
    var fixture: Fixture = .{};
    defer fixture.deinit();
    try fixture.add("--em(--x <length>) returns <length>", &.{"result: var(--x)"});
    try fixture.add("--em-result() returns <length>", &.{"result: 2em"});
    const parent = try fixture.style(null, "font-size: 10px");
    defer parent.destroy();
    const child = try fixture.style(parent, "font-size: --em-result(); border-left-style: solid; border-left-width: --em(2em); --d: --em(2em)");
    defer child.destroy();
    try expectResolved(child, .font_size, "20px");
    try expectResolved(child, .border_left_width, "40px");
    try expectCustom(child, "--d", "40px");
}

test "if()'s style() query on a name a caller's frame holds uses that frame's parameter type" {
    var fixture: Fixture = .{};
    defer fixture.deinit();
    // function-parameter-types.tentative.html "A parameter retains its type
    // (parent stack frame)" and "A parameter type acts as a local
    // registration (parent stack frame)".
    try fixture.add("--f()", &.{"result: if(style(--c: red): PASS; else: FAIL)"});
    try fixture.add("--g(--c <color>)", &.{"result: --f()"});
    try fixture.add("--h()", &.{"result: if(style(--c: blue): PASS; else: FAIL)"});
    try fixture.add("--k(--c <color>)", &.{"--c: #00f; result: --h()"});
    try fixture.add("--local(--c <color>)", &.{"result: if(style(--c: red): PASS; else: FAIL)"});
    const style = try fixture.style(null, "--a: --g(#f00); --b: --k(#f00); --c2: --local(#f00)");
    defer style.destroy();
    try expectCustom(style, "--a", "PASS");
    try expectCustom(style, "--b", "PASS");
    try expectCustom(style, "--c2", "PASS");
}
