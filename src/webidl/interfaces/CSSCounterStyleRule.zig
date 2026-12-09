//! Generated from: css-counter-styles.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const CSSCounterStyleRuleImpl = @import("impls").CSSCounterStyleRule;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const CSSRule = @import("interfaces").CSSRule;
const CSSStyleSheet = @import("interfaces").CSSStyleSheet;
const CSSOMString = @import("typedefs").CSSOMString;

pub const CSSCounterStyleRule = struct {
    pub const Meta = struct {
        pub const name = "CSSCounterStyleRule";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = CSSRule.State;
        pub const ParentInterface = CSSRule;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("CSSCounterStyleRule", implemented, .{
            .{ "name", "get_name", "set_name" },
            .{ "system", "get_system", "set_system" },
            .{ "symbols", "get_symbols", "set_symbols" },
            .{ "additiveSymbols", "get_additiveSymbols", "set_additiveSymbols" },
            .{ "negative", "get_negative", "set_negative" },
            .{ "prefix", "get_prefix", "set_prefix" },
            .{ "suffix", "get_suffix", "set_suffix" },
            .{ "range", "get_range", "set_range" },
            .{ "pad", "get_pad", "set_pad" },
            .{ "speakAs", "get_speakAs", "set_speakAs" },
            .{ "fallback", "get_fallback", "set_fallback" },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Methods defined/overridden by this interface
        pub const own_methods = .{};

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("CSSCounterStyleRule", implemented, .{
            .{ "name", "get_name", "set_name" },
            .{ "system", "get_system", "set_system" },
            .{ "symbols", "get_symbols", "set_symbols" },
            .{ "additiveSymbols", "get_additiveSymbols", "set_additiveSymbols" },
            .{ "negative", "get_negative", "set_negative" },
            .{ "prefix", "get_prefix", "set_prefix" },
            .{ "suffix", "get_suffix", "set_suffix" },
            .{ "range", "get_range", "set_range" },
            .{ "pad", "get_pad", "set_pad" },
            .{ "speakAs", "get_speakAs", "set_speakAs" },
            .{ "fallback", "get_fallback", "set_fallback" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("CSSCounterStyleRule", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*CSSCounterStyleRuleImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_additiveSymbols = if (implemented.get_additiveSymbols) &get_additiveSymbols else null,
        .get_fallback = if (implemented.get_fallback) &get_fallback else null,
        .get_name = if (implemented.get_name) &get_name else null,
        .get_negative = if (implemented.get_negative) &get_negative else null,
        .get_pad = if (implemented.get_pad) &get_pad else null,
        .get_prefix = if (implemented.get_prefix) &get_prefix else null,
        .get_range = if (implemented.get_range) &get_range else null,
        .get_speakAs = if (implemented.get_speakAs) &get_speakAs else null,
        .get_suffix = if (implemented.get_suffix) &get_suffix else null,
        .get_symbols = if (implemented.get_symbols) &get_symbols else null,
        .get_system = if (implemented.get_system) &get_system else null,

        .set_additiveSymbols = if (implemented.set_additiveSymbols) &set_additiveSymbols else null,
        .set_fallback = if (implemented.set_fallback) &set_fallback else null,
        .set_name = if (implemented.set_name) &set_name else null,
        .set_negative = if (implemented.set_negative) &set_negative else null,
        .set_pad = if (implemented.set_pad) &set_pad else null,
        .set_prefix = if (implemented.set_prefix) &set_prefix else null,
        .set_range = if (implemented.set_range) &set_range else null,
        .set_speakAs = if (implemented.set_speakAs) &set_speakAs else null,
        .set_suffix = if (implemented.set_suffix) &set_suffix else null,
        .set_symbols = if (implemented.set_symbols) &set_symbols else null,
        .set_system = if (implemented.set_system) &set_system else null,

        .deinit = &deinit,
    };
    pub const vtable = runtime.buildVTable(&delegates, Meta.name, State);

    /// Make a new instance: the construction chain, this interface's State
    /// and vtable.
    pub fn init(allocator: std.mem.Allocator, ctx: runtime.Context) !*runtime.Instance {
        return initChain(allocator, State, &vtable, ctx, .{});
    }

    /// Make a new instance with construction arguments: facts given at
    /// construction, as a C++ constructor's parameters. Each field of `args`
    /// must be taken by an impl on the chain (its `construction_args`).
    pub fn initWith(allocator: std.mem.Allocator, ctx: runtime.Context, args: anytype) !*runtime.Instance {
        inline for (@typeInfo(@TypeOf(args)).@"struct".field_names) |field_name| {
            if (comptime !takesConstructionArg(field_name)) @compileError("CSSCounterStyleRule has no construction argument '" ++ field_name ++ "'");
        }
        return initChain(allocator, State, &vtable, ctx, args);
    }

    /// The construction chain for a descendant's State and vtable, for an
    /// impl that still chains by hand.
    pub fn initWithState(
        allocator: std.mem.Allocator,
        comptime StateType: type,
        vtable_ptr: *const runtime.VTable,
        ctx: runtime.Context,
    ) !*runtime.Instance {
        return initChain(allocator, StateType, vtable_ptr, ctx, .{});
    }

    /// The construction chain: the parent interface's, then the impl's own
    /// steps (`initOwn`), whose failure unwinds the parent's part and frees
    /// the slot. An impl that still defines `init` chains by hand.
    pub inline fn initChain(
        allocator: std.mem.Allocator,
        comptime StateType: type,
        vtable_ptr: *const runtime.VTable,
        ctx: runtime.Context,
        args: anytype,
    ) !*runtime.Instance {
        if (comptime @hasDecl(CSSCounterStyleRuleImpl, "init") and @hasDecl(CSSCounterStyleRuleImpl, "initOwn")) @compileError("CSSCounterStyleRuleImpl defines both init and initOwn");
        if (comptime @hasDecl(CSSCounterStyleRuleImpl, "init")) return CSSCounterStyleRuleImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(CSSCounterStyleRuleImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try CSSCounterStyleRuleImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(CSSCounterStyleRuleImpl, "init")) return false;
        if (comptime @hasDecl(CSSCounterStyleRuleImpl, "construction_args")) {
            inline for (CSSCounterStyleRuleImpl.construction_args) |arg| {
                if (comptime std.mem.eql(u8, arg, name)) return true;
            }
        }
        return Meta.ParentInterface.takesConstructionArg(name);
    }

    /// The vtable's destructor: the destruction chain.
    pub fn deinit(instance: *runtime.Instance) void {
        deinitChain(instance);
    }

    /// The destruction chain: the impl's own part (`deinitOwn`), then the
    /// parent interface's - construction in reverse. An impl that still
    /// defines `deinit` chains by hand.
    pub inline fn deinitChain(instance: *runtime.Instance) void {
        if (comptime @hasDecl(CSSCounterStyleRuleImpl, "deinit") and @hasDecl(CSSCounterStyleRuleImpl, "deinitOwn")) @compileError("CSSCounterStyleRuleImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(CSSCounterStyleRuleImpl, "deinit")) return CSSCounterStyleRuleImpl.deinit(instance);
        if (comptime @hasDecl(CSSCounterStyleRuleImpl, "deinitOwn")) CSSCounterStyleRuleImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "CSSCounterStyleRule")) {
            if (comptime @hasDecl(impls.CSSCounterStyleRule, "installHooks")) impls.CSSCounterStyleRule.installHooks();
        }
    }

    pub fn get_name(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_name) @compileError("CSSCounterStyleRuleImpl declares no get_name: CSSCounterStyleRule.name is not implemented");
        return try CSSCounterStyleRuleImpl.get_name(instance);
    }

    pub fn set_name(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_name) @compileError("CSSCounterStyleRuleImpl declares no set_name: CSSCounterStyleRule.name is not implemented");
        try CSSCounterStyleRuleImpl.set_name(instance, value);
    }

    pub fn get_system(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_system) @compileError("CSSCounterStyleRuleImpl declares no get_system: CSSCounterStyleRule.system is not implemented");
        return try CSSCounterStyleRuleImpl.get_system(instance);
    }

    pub fn set_system(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_system) @compileError("CSSCounterStyleRuleImpl declares no set_system: CSSCounterStyleRule.system is not implemented");
        try CSSCounterStyleRuleImpl.set_system(instance, value);
    }

    pub fn get_symbols(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_symbols) @compileError("CSSCounterStyleRuleImpl declares no get_symbols: CSSCounterStyleRule.symbols is not implemented");
        return try CSSCounterStyleRuleImpl.get_symbols(instance);
    }

    pub fn set_symbols(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_symbols) @compileError("CSSCounterStyleRuleImpl declares no set_symbols: CSSCounterStyleRule.symbols is not implemented");
        try CSSCounterStyleRuleImpl.set_symbols(instance, value);
    }

    pub fn get_additiveSymbols(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_additiveSymbols) @compileError("CSSCounterStyleRuleImpl declares no get_additiveSymbols: CSSCounterStyleRule.additiveSymbols is not implemented");
        return try CSSCounterStyleRuleImpl.get_additiveSymbols(instance);
    }

    pub fn set_additiveSymbols(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_additiveSymbols) @compileError("CSSCounterStyleRuleImpl declares no set_additiveSymbols: CSSCounterStyleRule.additiveSymbols is not implemented");
        try CSSCounterStyleRuleImpl.set_additiveSymbols(instance, value);
    }

    pub fn get_negative(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_negative) @compileError("CSSCounterStyleRuleImpl declares no get_negative: CSSCounterStyleRule.negative is not implemented");
        return try CSSCounterStyleRuleImpl.get_negative(instance);
    }

    pub fn set_negative(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_negative) @compileError("CSSCounterStyleRuleImpl declares no set_negative: CSSCounterStyleRule.negative is not implemented");
        try CSSCounterStyleRuleImpl.set_negative(instance, value);
    }

    pub fn get_prefix(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_prefix) @compileError("CSSCounterStyleRuleImpl declares no get_prefix: CSSCounterStyleRule.prefix is not implemented");
        return try CSSCounterStyleRuleImpl.get_prefix(instance);
    }

    pub fn set_prefix(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_prefix) @compileError("CSSCounterStyleRuleImpl declares no set_prefix: CSSCounterStyleRule.prefix is not implemented");
        try CSSCounterStyleRuleImpl.set_prefix(instance, value);
    }

    pub fn get_suffix(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_suffix) @compileError("CSSCounterStyleRuleImpl declares no get_suffix: CSSCounterStyleRule.suffix is not implemented");
        return try CSSCounterStyleRuleImpl.get_suffix(instance);
    }

    pub fn set_suffix(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_suffix) @compileError("CSSCounterStyleRuleImpl declares no set_suffix: CSSCounterStyleRule.suffix is not implemented");
        try CSSCounterStyleRuleImpl.set_suffix(instance, value);
    }

    pub fn get_range(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_range) @compileError("CSSCounterStyleRuleImpl declares no get_range: CSSCounterStyleRule.range is not implemented");
        return try CSSCounterStyleRuleImpl.get_range(instance);
    }

    pub fn set_range(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_range) @compileError("CSSCounterStyleRuleImpl declares no set_range: CSSCounterStyleRule.range is not implemented");
        try CSSCounterStyleRuleImpl.set_range(instance, value);
    }

    pub fn get_pad(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_pad) @compileError("CSSCounterStyleRuleImpl declares no get_pad: CSSCounterStyleRule.pad is not implemented");
        return try CSSCounterStyleRuleImpl.get_pad(instance);
    }

    pub fn set_pad(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_pad) @compileError("CSSCounterStyleRuleImpl declares no set_pad: CSSCounterStyleRule.pad is not implemented");
        try CSSCounterStyleRuleImpl.set_pad(instance, value);
    }

    pub fn get_speakAs(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_speakAs) @compileError("CSSCounterStyleRuleImpl declares no get_speakAs: CSSCounterStyleRule.speakAs is not implemented");
        return try CSSCounterStyleRuleImpl.get_speakAs(instance);
    }

    pub fn set_speakAs(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_speakAs) @compileError("CSSCounterStyleRuleImpl declares no set_speakAs: CSSCounterStyleRule.speakAs is not implemented");
        try CSSCounterStyleRuleImpl.set_speakAs(instance, value);
    }

    pub fn get_fallback(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_fallback) @compileError("CSSCounterStyleRuleImpl declares no get_fallback: CSSCounterStyleRule.fallback is not implemented");
        return try CSSCounterStyleRuleImpl.get_fallback(instance);
    }

    pub fn set_fallback(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_fallback) @compileError("CSSCounterStyleRuleImpl declares no set_fallback: CSSCounterStyleRule.fallback is not implemented");
        try CSSCounterStyleRuleImpl.set_fallback(instance, value);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_name = @hasDecl(CSSCounterStyleRuleImpl, "get_name"),
        .set_name = @hasDecl(CSSCounterStyleRuleImpl, "set_name"),
        .get_system = @hasDecl(CSSCounterStyleRuleImpl, "get_system"),
        .set_system = @hasDecl(CSSCounterStyleRuleImpl, "set_system"),
        .get_symbols = @hasDecl(CSSCounterStyleRuleImpl, "get_symbols"),
        .set_symbols = @hasDecl(CSSCounterStyleRuleImpl, "set_symbols"),
        .get_additiveSymbols = @hasDecl(CSSCounterStyleRuleImpl, "get_additiveSymbols"),
        .set_additiveSymbols = @hasDecl(CSSCounterStyleRuleImpl, "set_additiveSymbols"),
        .get_negative = @hasDecl(CSSCounterStyleRuleImpl, "get_negative"),
        .set_negative = @hasDecl(CSSCounterStyleRuleImpl, "set_negative"),
        .get_prefix = @hasDecl(CSSCounterStyleRuleImpl, "get_prefix"),
        .set_prefix = @hasDecl(CSSCounterStyleRuleImpl, "set_prefix"),
        .get_suffix = @hasDecl(CSSCounterStyleRuleImpl, "get_suffix"),
        .set_suffix = @hasDecl(CSSCounterStyleRuleImpl, "set_suffix"),
        .get_range = @hasDecl(CSSCounterStyleRuleImpl, "get_range"),
        .set_range = @hasDecl(CSSCounterStyleRuleImpl, "set_range"),
        .get_pad = @hasDecl(CSSCounterStyleRuleImpl, "get_pad"),
        .set_pad = @hasDecl(CSSCounterStyleRuleImpl, "set_pad"),
        .get_speakAs = @hasDecl(CSSCounterStyleRuleImpl, "get_speakAs"),
        .set_speakAs = @hasDecl(CSSCounterStyleRuleImpl, "set_speakAs"),
        .get_fallback = @hasDecl(CSSCounterStyleRuleImpl, "get_fallback"),
        .set_fallback = @hasDecl(CSSCounterStyleRuleImpl, "set_fallback"),
    };
};
