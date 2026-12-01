//! Implementation for the TrustedTypePolicy interface (Trusted Types 2.3.2).
//!
//! A policy has a name and options - the author's createHTML, createScript
//! and createScriptURL callbacks - and makes Trusted Type objects through
//! them (3.2 "create a trusted type", 3.3 "get trusted type policy value").
//! Only TrustedTypePolicyFactory.createPolicy makes one, through
//! dom.trusted_types; the default policy's options run from there too, when
//! a sink is handed a string (3.5).
//!
//! The callbacks are kept as values the policy's wrapper traces
//! (engine.traceValue), never as roots: a callback that closes over its
//! policy - or over the page - still goes with the policy once script holds
//! neither. Blink keeps `TrustedTypePolicyOptions` as a traced member.
//!
//! Spec: https://w3c.github.io/trusted-types/dist/spec/#trusted-type-policy

const std = @import("std");
const runtime = @import("runtime");
const engine = @import("engine");
const interfaces = @import("interfaces");
const dom = @import("dom");
const webidl = @import("webidl");
const dictionaries = @import("dictionaries");
const callbacks = @import("callbacks");
const TrustedTypePolicy = interfaces.TrustedTypePolicy;

const Kind = dom.trusted_types.Kind;

pub const State = TrustedTypePolicy.State;

pub const InternalState = struct {
    allocator: std.mem.Allocator,
    /// The policy's name, owned.
    name: []u8,
    /// Which of options["createHTML"], ["createScript"], ["createScriptURL"]
    /// exist; the functions themselves are traced in the slot named after
    /// their option.
    has_option: std.EnumArray(Kind, bool) = .initFill(false),
    /// Whether options["createParserOptions"] exists (traced in
    /// `parser_options_slot`).
    has_parser_options: bool = false,
};

fn slotFor(kind: Kind) engine.TracedSlot {
    return .{ .name = kind.functionName() };
}

/// The slot options["createParserOptions"] is traced in.
const parser_options_slot: engine.TracedSlot = .{ .name = "createParserOptions" };

pub fn init(
    allocator: std.mem.Allocator,
    comptime StateType: type,
    vtable: *const runtime.VTable,
    ctx: runtime.Context,
) !*runtime.Instance {
    const instance = try runtime.Instance.init(allocator, StateType, vtable, ctx);
    errdefer runtime.Instance.deinit(instance);
    const internal = try allocator.create(InternalState);
    internal.* = .{ .allocator = allocator, .name = &.{} };
    instance.getState(StateType).own._internal = internal;
    return instance;
}

pub fn deinit(instance: *runtime.Instance) void {
    const state = instance.getState(State);
    if (state.own._internal) |internal| {
        // A policy freed before it was ever wrapped holds its options
        // strongly; let them go. A wrapped one's edges died with its wrapper.
        for ([_]Kind{ .html, .script, .script_url }) |kind| {
            if (internal.has_option.get(kind)) engine.forgetTracedChild(instance, slotFor(kind));
        }
        if (internal.has_parser_options) engine.forgetTracedChild(instance, parser_options_slot);
        internal.allocator.free(internal.name);
        internal.allocator.destroy(internal);
        state.own._internal = null;
    }
    // NOTE: Do NOT call runtime.Instance.deinit() - GC layer handles slab freeing
}

pub fn installHooks() void {
    dom.trusted_types.installPolicy(.{
        .create = &create,
        .policy_value = &policyValue,
        .parser_options_value = &parserOptionsValue,
        .has_parser_options = &hasParserOptions,
    });
}

fn internalOf(instance: *runtime.Instance) ?*InternalState {
    if (instance.vtable != &TrustedTypePolicy.vtable) return null;
    return instance.getState(State).own._internal;
}

/// 3.1 steps 4-6: a new policy in `realm` named `name` (copied), with the
/// options given - each traced from the policy, which keeps no other hold.
fn create(realm: runtime.Context, name: []const u8, options: dom.trusted_types.PolicyOptions) anyerror!*runtime.Instance {
    // 4. "Let policy be a new TrustedTypePolicy object."
    const instance = try TrustedTypePolicy.init(realm.allocator, realm);
    errdefer TrustedTypePolicy.deinit(instance);
    const internal = instance.getState(State).own._internal.?;
    // 5. "Set policy's name property value to policyName."
    internal.name = try internal.allocator.dupe(u8, name);
    // 6. "Set policy's options value to «[ "createHTML" ->
    // options["createHTML"], ... ]»."
    for ([_]Kind{ .html, .script, .script_url }) |kind| {
        const callback = options.get(kind) orelse continue;
        try engine.traceValueChecked(instance, callback.function.borrow(), slotFor(kind));
        internal.has_option.set(kind, true);
    }
    if (options.parser_options) |callback| {
        try engine.traceValueChecked(instance, callback.function.borrow(), parser_options_slot);
        internal.has_parser_options = true;
    }
    return instance;
}

/// Whether `policy` has options["createParserOptions"].
fn hasParserOptions(policy: *runtime.Instance) bool {
    const internal = internalOf(policy) orelse return false;
    return internal.has_parser_options;
}

/// 3.3 "Get Trusted Type policy value" for "TrustedHTMLParserOptions":
/// steps 1-3 (the function, or null / a TypeError when missing), 5-7 (args
/// « argument » + `arguments`, invoked with "rethrow") via generated
/// `callbacks.call.CreateParserOptionsCallback.invoke`. The returned
/// `Held(?SetHTMLUnsafeOptions)` is OWNED (`release(policy.ctx.allocator)`).
fn parserOptionsValue(
    policy: *runtime.Instance,
    argument: dictionaries.SetHTMLUnsafeOptions,
    arguments: []const runtime.JSValue,
    throw_if_missing: bool,
) anyerror!?engine.Held(?dictionaries.SetHTMLUnsafeOptions) {
    const internal = internalOf(policy) orelse return error.TypeError;
    const realm = policy.ctx;
    // 2. "Let function be policy's options[functionName]."
    const function = if (internal.has_parser_options) engine.tracedValue(policy, parser_options_slot) else null;
    // 3. Missing: a TypeError when throwIfMissing, else null.
    const held = function orelse {
        if (throw_if_missing) return error.TypeError;
        return null;
    };
    defer held.release();
    // 5-7. Invoke CreateParserOptionsCallback with « argument » + arguments and "rethrow".
    const callback: engine.CallbackFunction = .{ .function = held, .context = null };
    const returned = try callbacks.call.CreateParserOptionsCallback.invoke(
        realm,
        &callback,
        .undefined,
        .{ .options = argument, .arguments = arguments },
        .rethrow,
        realm.allocator,
    );
    switch (returned) {
        .throw => |exception| {
            defer exception.release();
            try engine.throwValue(realm, exception.borrow());
            return error.ExceptionPending;
        },
        .normal => |result| return result,
    }
}

/// 3.3 "Get Trusted Type policy value": the option for `kind` invoked with
/// « value » + `arguments` and "rethrow" via the generated callback invoker
/// (DOMString?, USVString? for createScriptURL). OWNED by `allocator`; null
/// for a null or undefined result.
fn policyValue(
    policy: *runtime.Instance,
    kind: Kind,
    value: []const u8,
    arguments: []const runtime.JSValue,
    throw_if_missing: bool,
    allocator: std.mem.Allocator,
) anyerror!?[]u8 {
    const internal = internalOf(policy) orelse return error.TypeError;
    const realm = policy.ctx;
    // 1-2. "Let function be policy's options[functionName]."
    const function = if (internal.has_option.get(kind)) engine.tracedValue(policy, slotFor(kind)) else null;
    // 3. "If function is null, then: if throwIfMissing throw a TypeError,
    // else return null."
    const held = function orelse {
        if (throw_if_missing) return error.TypeError;
        return null;
    };
    defer held.release();
    // 4-7. Invoke the generated callback with « value » + arguments and "rethrow".
    const callback: engine.CallbackFunction = .{ .function = held, .context = null };
    const input_str = runtime.DOMString.initInterned(value);
    switch (kind) {
        .html => {
            const returned = try callbacks.call.CreateHTMLCallback.invoke(realm, &callback, .undefined, .{ .input = input_str, .arguments = arguments }, .rethrow, allocator);
            switch (returned) {
                .throw => |exception| {
                    defer exception.release();
                    try engine.throwValue(realm, exception.borrow());
                    return error.ExceptionPending;
                },
                .normal => |result| {
                    defer result.release(allocator);
                    const s = result.value orelse return null;
                    return try allocator.dupe(u8, s.asSlice());
                },
            }
        },
        .script => {
            const returned = try callbacks.call.CreateScriptCallback.invoke(realm, &callback, .undefined, .{ .input = input_str, .arguments = arguments }, .rethrow, allocator);
            switch (returned) {
                .throw => |exception| {
                    defer exception.release();
                    try engine.throwValue(realm, exception.borrow());
                    return error.ExceptionPending;
                },
                .normal => |result| {
                    defer result.release(allocator);
                    const s = result.value orelse return null;
                    return try allocator.dupe(u8, s.asSlice());
                },
            }
        },
        .script_url => {
            const returned = try callbacks.call.CreateScriptURLCallback.invoke(realm, &callback, .undefined, .{ .input = input_str, .arguments = arguments }, .rethrow, allocator);
            switch (returned) {
                .throw => |exception| {
                    defer exception.release();
                    try engine.throwValue(realm, exception.borrow());
                    return error.ExceptionPending;
                },
                .normal => |result| {
                    defer result.release(allocator);
                    const s = result.value orelse return null;
                    return try allocator.dupe(u8, s);
                },
            }
        },
    }
}

/// 3.2 "Create a Trusted Type" given this policy, `kind`, `input` and
/// `arguments`.
fn createTrustedType(instance: *runtime.Instance, kind: Kind, input: runtime.DOMString, arguments: []const runtime.JSValue) anyerror!*runtime.Instance {
    const allocator = instance.ctx.allocator;
    // 1-2. Get trusted type policy value with throwIfMissing true; its error
    // is rethrown.
    const policy_value = try policyValue(instance, kind, input.asSlice(), arguments, true, allocator);
    defer if (policy_value) |v| allocator.free(v);
    // 3-4. "Let dataString be the result of stringifying policyValue"; the
    // empty string for null or undefined.
    const data = policy_value orelse "";
    // 5. A new instance with its data set to dataString, in this policy's
    // relevant realm.
    return dom.trusted_types.createValue(instance.ctx, kind, data);
}

/// "The name getter steps are to return this's name."
pub fn get_name(instance: *runtime.Instance) anyerror!runtime.DOMString {
    const internal = internalOf(instance) orelse return error.TypeError;
    return runtime.DOMString.initDupe(instance.ctx.allocator, internal.name);
}

/// createHTML(input, ...arguments): create a trusted type with "TrustedHTML".
pub fn call_createHTML(instance: *runtime.Instance, input: runtime.DOMString, arguments: []const runtime.JSValue) anyerror!*runtime.Instance {
    return createTrustedType(instance, .html, input, arguments);
}

/// createScript(input, ...arguments): create a trusted type with
/// "TrustedScript".
pub fn call_createScript(instance: *runtime.Instance, input: runtime.DOMString, arguments: []const runtime.JSValue) anyerror!*runtime.Instance {
    return createTrustedType(instance, .script, input, arguments);
}

/// createParserOptions(options, ...arguments): create a trusted type with
/// "TrustedHTMLParserOptions" (3.2 step 3, html.parser_options).
pub fn call_createParserOptions(instance: *runtime.Instance, options: webidl.Opt(dictionaries.SetHTMLUnsafeOptions), arguments: []const runtime.JSValue) anyerror!*runtime.Instance {
    if (internalOf(instance) == null) return error.TypeError;
    const given = options.getOrDefault(.{});
    return @import("html").parser_options.createForPolicy(instance, given.sanitizer, given.runScripts, arguments);
}

/// createScriptURL(input, ...arguments): create a trusted type with
/// "TrustedScriptURL".
pub fn call_createScriptURL(instance: *runtime.Instance, input: runtime.DOMString, arguments: []const runtime.JSValue) anyerror!*runtime.Instance {
    return createTrustedType(instance, .script_url, input, arguments);
}
