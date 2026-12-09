//! Generated from: css-typed-om.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const CSSOKLabImpl = @import("impls").CSSOKLab;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const CSSColorValue = @import("interfaces").CSSColorValue;
const CSSColorPercent = @import("typedefs").CSSColorPercent;
const CSSStyleValue = @import("interfaces").CSSStyleValue;
const CSSColorValueOrCSSStyleValue = @import("typedefs").CSSColorValueOrCSSStyleValue;
const USVString = @import("typedefs").USVString;
const CSSColorNumber = @import("typedefs").CSSColorNumber;
const DOMString = @import("typedefs").DOMString;

pub const CSSOKLab = struct {
    pub const Meta = struct {
        pub const name = "CSSOKLab";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = CSSColorValue.State;
        pub const ParentInterface = CSSColorValue;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier_list = &.{ "Window", "Worker", "PaintWorklet", "LayoutWorklet" } } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{
            .Window = true,
            .Worker = true,
            .PaintWorklet = true,
            .LayoutWorklet = true,
        };

        /// Globals with no interface object for this interface (golden rule 2:
        /// src/webidl/codegen/interface_object_removals.zig); "*" is every global.
        pub const no_interface_object_in = .{"*"};

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("CSSOKLab", implemented, .{
            .{ "l", "get_l", "set_l" },
            .{ "a", "get_a", "set_a" },
            .{ "b", "get_b", "set_b" },
            .{ "alpha", "get_alpha", "set_alpha" },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Methods defined/overridden by this interface
        pub const own_methods = .{};

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{
            "parse",
            "parseAll",
            "parse",
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("CSSOKLab", implemented, .{
            .{ "l", "get_l", "set_l" },
            .{ "a", "get_a", "set_a" },
            .{ "b", "get_b", "set_b" },
            .{ "alpha", "get_alpha", "set_alpha" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("CSSOKLab", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*CSSOKLabImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_a = if (implemented.get_a) &get_a else null,
        .get_alpha = if (implemented.get_alpha) &get_alpha else null,
        .get_b = if (implemented.get_b) &get_b else null,
        .get_l = if (implemented.get_l) &get_l else null,

        .set_a = if (implemented.set_a) &set_a else null,
        .set_alpha = if (implemented.set_alpha) &set_alpha else null,
        .set_b = if (implemented.set_b) &set_b else null,
        .set_l = if (implemented.set_l) &set_l else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("CSSOKLab has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(CSSOKLabImpl, "init") and @hasDecl(CSSOKLabImpl, "initOwn")) @compileError("CSSOKLabImpl defines both init and initOwn");
        if (comptime @hasDecl(CSSOKLabImpl, "init")) return CSSOKLabImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(CSSOKLabImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try CSSOKLabImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(CSSOKLabImpl, "init")) return false;
        if (comptime @hasDecl(CSSOKLabImpl, "construction_args")) {
            inline for (CSSOKLabImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(CSSOKLabImpl, "deinit") and @hasDecl(CSSOKLabImpl, "deinitOwn")) @compileError("CSSOKLabImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(CSSOKLabImpl, "deinit")) return CSSOKLabImpl.deinit(instance);
        if (comptime @hasDecl(CSSOKLabImpl, "deinitOwn")) CSSOKLabImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "CSSOKLab")) {
            if (comptime @hasDecl(impls.CSSOKLab, "installHooks")) impls.CSSOKLab.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 3;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context, l: CSSColorPercent, a: CSSColorNumber, b: CSSColorNumber, alpha: webidl.Opt(CSSColorPercent)) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("CSSOKLabImpl declares no call_constructor: CSSOKLab's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(CSSOKLabImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try CSSOKLabImpl.call_constructor(instance, l, a, b, alpha);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try CSSOKLabImpl.call_constructor(ctx, l, a, b, alpha);
        }
    }

    pub fn get_l(instance: *runtime.Instance) anyerror!CSSColorPercent {
        if (comptime !implemented.get_l) @compileError("CSSOKLabImpl declares no get_l: CSSOKLab.l is not implemented");
        return try CSSOKLabImpl.get_l(instance);
    }

    pub fn set_l(instance: *runtime.Instance, value: CSSColorPercent) anyerror!void {
        if (comptime !implemented.set_l) @compileError("CSSOKLabImpl declares no set_l: CSSOKLab.l is not implemented");
        try CSSOKLabImpl.set_l(instance, value);
    }

    pub fn get_a(instance: *runtime.Instance) anyerror!CSSColorNumber {
        if (comptime !implemented.get_a) @compileError("CSSOKLabImpl declares no get_a: CSSOKLab.a is not implemented");
        return try CSSOKLabImpl.get_a(instance);
    }

    pub fn set_a(instance: *runtime.Instance, value: CSSColorNumber) anyerror!void {
        if (comptime !implemented.set_a) @compileError("CSSOKLabImpl declares no set_a: CSSOKLab.a is not implemented");
        try CSSOKLabImpl.set_a(instance, value);
    }

    pub fn get_b(instance: *runtime.Instance) anyerror!CSSColorNumber {
        if (comptime !implemented.get_b) @compileError("CSSOKLabImpl declares no get_b: CSSOKLab.b is not implemented");
        return try CSSOKLabImpl.get_b(instance);
    }

    pub fn set_b(instance: *runtime.Instance, value: CSSColorNumber) anyerror!void {
        if (comptime !implemented.set_b) @compileError("CSSOKLabImpl declares no set_b: CSSOKLab.b is not implemented");
        try CSSOKLabImpl.set_b(instance, value);
    }

    pub fn get_alpha(instance: *runtime.Instance) anyerror!CSSColorPercent {
        if (comptime !implemented.get_alpha) @compileError("CSSOKLabImpl declares no get_alpha: CSSOKLab.alpha is not implemented");
        return try CSSOKLabImpl.get_alpha(instance);
    }

    pub fn set_alpha(instance: *runtime.Instance, value: CSSColorPercent) anyerror!void {
        if (comptime !implemented.set_alpha) @compileError("CSSOKLabImpl declares no set_alpha: CSSOKLab.alpha is not implemented");
        try CSSOKLabImpl.set_alpha(instance, value);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_l = false, // CSSOKLabImpl.get_l is a NotImplemented stub
        .set_l = false, // CSSOKLabImpl.set_l is a NotImplemented stub
        .get_a = false, // CSSOKLabImpl.get_a is a NotImplemented stub
        .set_a = false, // CSSOKLabImpl.set_a is a NotImplemented stub
        .get_b = false, // CSSOKLabImpl.get_b is a NotImplemented stub
        .set_b = false, // CSSOKLabImpl.set_b is a NotImplemented stub
        .get_alpha = false, // CSSOKLabImpl.get_alpha is a NotImplemented stub
        .set_alpha = false, // CSSOKLabImpl.set_alpha is a NotImplemented stub
        .call_constructor = @hasDecl(CSSOKLabImpl, "call_constructor"),
    };
};
