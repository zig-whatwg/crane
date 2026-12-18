//! CSS Mixins 1 §7.1: the CSSOM view of an @function rule. Its child CSS
//! rules (the body's CSSFunctionDeclarations runs and conditional rules)
//! are CSSGroupingRule's; this reads the prelude's definition.
//!
//! Spec: https://drafts.csswg.org/css-mixins-1/#the-cssfunctionrule-interface
const std = @import("std");
const runtime = @import("runtime");
const engine = @import("engine");
const interfaces = @import("interfaces");
const typedefs = @import("typedefs");
const dom = @import("dom");
const css = @import("css");

pub const State = interfaces.CSSFunctionRule.State;
pub const InternalState = struct {};
pub const ImplError = error{InvalidStateError};

fn definitionOf(instance: *runtime.Instance) !*const css.custom_functions.Definition {
    const rule = dom.style.hooks.cssRuleOf(instance) orelse return error.InvalidStateError;
    if (rule.data != .function) return error.InvalidStateError;
    return rule.data.function.definition;
}

/// name: "The name of the custom function" (decoded; Blink returns the
/// name as parsed, unescaped).
pub fn get_name(instance: *runtime.Instance) anyerror!typedefs.CSSOMString {
    return runtime.DOMString.initDupe(instance.ctx.allocator, (try definitionOf(instance)).name);
}

/// returnType: "The return type of the custom function, represented as a
/// syntax string. If the custom function has no return type, returns "*"."
pub fn get_returnType(instance: *runtime.Instance) anyerror!typedefs.CSSOMString {
    const definition = try definitionOf(instance);
    const allocator = instance.ctx.allocator;
    var out: std.ArrayList(u8) = .empty;
    defer out.deinit(allocator);
    try css.custom_functions.serializeSyntax(&definition.return_type, &out, allocator);
    return runtime.DOMString.initDupe(allocator, out.items);
}

/// getParameters(): a FunctionParameter per parameter - its name, its type
/// as a syntax string ("*" when it has none) and, only when it has one, its
/// default value (Blink CSSFunctionRule::getParameters).
pub fn call_getParameters(instance: *runtime.Instance) anyerror!runtime.JSValue {
    const definition = try definitionOf(instance);
    const realm = engine.currentRealm() orelse instance.ctx;
    const allocator = instance.ctx.allocator;
    var texts: std.ArrayList(u8) = .empty;
    defer texts.deinit(allocator);
    // The texts first, all in one buffer, so no slice moves under a member.
    const Span = struct { type_start: usize, type_end: usize, default_end: ?usize };
    const spans = try allocator.alloc(Span, definition.parameters.len);
    defer allocator.free(spans);
    for (definition.parameters, spans) |*parameter, *span| {
        span.type_start = texts.items.len;
        try css.custom_functions.serializeSyntax(&parameter.type, &texts, allocator);
        span.type_end = texts.items.len;
        span.default_end = if (try parameter.serializeDefault(&texts, allocator)) texts.items.len else null;
    }
    var objects: std.ArrayList(engine.Owned) = .empty;
    defer {
        for (objects.items) |object| object.release();
        objects.deinit(allocator);
    }
    for (definition.parameters, spans) |*parameter, span| {
        var members: std.ArrayList(runtime.DictionaryMember) = .empty;
        defer members.deinit(allocator);
        try members.append(allocator, .{ .name = "name", .value = runtime.JSValue.fromStringRef(parameter.name) });
        try members.append(allocator, .{ .name = "type", .value = runtime.JSValue.fromStringRef(texts.items[span.type_start..span.type_end]) });
        if (span.default_end) |end| try members.append(allocator, .{ .name = "defaultValue", .value = runtime.JSValue.fromStringRef(texts.items[span.type_end..end]) });
        try objects.append(allocator, try engine.createDictionaryObject(realm, members.items));
    }
    const values = try allocator.alloc(runtime.JSValue, objects.items.len);
    defer allocator.free(values);
    for (objects.items, values) |object, *value| value.* = object.borrow();
    const result = try engine.createSequenceOfValues(realm, values);
    return result.take();
}
