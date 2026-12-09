//! Generated from: css-typed-om.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const CSSOKLCHImpl = @import("impls").CSSOKLCH;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const CSSColorValue = @import("interfaces").CSSColorValue;
const CSSColorPercent = @import("typedefs").CSSColorPercent;
const CSSStyleValue = @import("interfaces").CSSStyleValue;
const CSSColorAngle = @import("typedefs").CSSColorAngle;
const CSSColorValueOrCSSStyleValue = @import("typedefs").CSSColorValueOrCSSStyleValue;
const USVString = @import("typedefs").USVString;
const DOMString = @import("typedefs").DOMString;

pub const CSSOKLCH = struct {
    pub const Meta = struct {
        pub const name = "CSSOKLCH";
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
        pub const properties = webidl.exposure.attributes("CSSOKLCH", implemented, .{
            .{ "l", "get_l", "set_l" },
            .{ "c", "get_c", "set_c" },
            .{ "h", "get_h", "set_h" },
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
        pub const eager_properties = webidl.exposure.attributes("CSSOKLCH", implemented, .{
            .{ "l", "get_l", "set_l" },
            .{ "c", "get_c", "set_c" },
            .{ "h", "get_h", "set_h" },
            .{ "alpha", "get_alpha", "set_alpha" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("CSSOKLCH", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*CSSOKLCHImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_alpha = if (implemented.get_alpha) &get_alpha else null,
        .get_c = if (implemented.get_c) &get_c else null,
        .get_h = if (implemented.get_h) &get_h else null,
        .get_l = if (implemented.get_l) &get_l else null,

        .set_alpha = if (implemented.set_alpha) &set_alpha else null,
        .set_c = if (implemented.set_c) &set_c else null,
        .set_h = if (implemented.set_h) &set_h else null,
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
            if (comptime !takesConstructionArg(field_name)) @compileError("CSSOKLCH has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(CSSOKLCHImpl, "init") and @hasDecl(CSSOKLCHImpl, "initOwn")) @compileError("CSSOKLCHImpl defines both init and initOwn");
        if (comptime @hasDecl(CSSOKLCHImpl, "init")) return CSSOKLCHImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(CSSOKLCHImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try CSSOKLCHImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(CSSOKLCHImpl, "init")) return false;
        if (comptime @hasDecl(CSSOKLCHImpl, "construction_args")) {
            inline for (CSSOKLCHImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(CSSOKLCHImpl, "deinit") and @hasDecl(CSSOKLCHImpl, "deinitOwn")) @compileError("CSSOKLCHImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(CSSOKLCHImpl, "deinit")) return CSSOKLCHImpl.deinit(instance);
        if (comptime @hasDecl(CSSOKLCHImpl, "deinitOwn")) CSSOKLCHImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "CSSOKLCH")) {
            if (comptime @hasDecl(impls.CSSOKLCH, "installHooks")) impls.CSSOKLCH.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 3;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context, l: CSSColorPercent, c: CSSColorPercent, h: CSSColorAngle, alpha: webidl.Opt(CSSColorPercent)) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("CSSOKLCHImpl declares no call_constructor: CSSOKLCH's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(CSSOKLCHImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try CSSOKLCHImpl.call_constructor(instance, l, c, h, alpha);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try CSSOKLCHImpl.call_constructor(ctx, l, c, h, alpha);
        }
    }

    pub fn get_l(instance: *runtime.Instance) anyerror!CSSColorPercent {
        if (comptime !implemented.get_l) @compileError("CSSOKLCHImpl declares no get_l: CSSOKLCH.l is not implemented");
        return try CSSOKLCHImpl.get_l(instance);
    }

    pub fn set_l(instance: *runtime.Instance, value: CSSColorPercent) anyerror!void {
        if (comptime !implemented.set_l) @compileError("CSSOKLCHImpl declares no set_l: CSSOKLCH.l is not implemented");
        try CSSOKLCHImpl.set_l(instance, value);
    }

    pub fn get_c(instance: *runtime.Instance) anyerror!CSSColorPercent {
        if (comptime !implemented.get_c) @compileError("CSSOKLCHImpl declares no get_c: CSSOKLCH.c is not implemented");
        return try CSSOKLCHImpl.get_c(instance);
    }

    pub fn set_c(instance: *runtime.Instance, value: CSSColorPercent) anyerror!void {
        if (comptime !implemented.set_c) @compileError("CSSOKLCHImpl declares no set_c: CSSOKLCH.c is not implemented");
        try CSSOKLCHImpl.set_c(instance, value);
    }

    pub fn get_h(instance: *runtime.Instance) anyerror!CSSColorAngle {
        if (comptime !implemented.get_h) @compileError("CSSOKLCHImpl declares no get_h: CSSOKLCH.h is not implemented");
        return try CSSOKLCHImpl.get_h(instance);
    }

    pub fn set_h(instance: *runtime.Instance, value: CSSColorAngle) anyerror!void {
        if (comptime !implemented.set_h) @compileError("CSSOKLCHImpl declares no set_h: CSSOKLCH.h is not implemented");
        try CSSOKLCHImpl.set_h(instance, value);
    }

    pub fn get_alpha(instance: *runtime.Instance) anyerror!CSSColorPercent {
        if (comptime !implemented.get_alpha) @compileError("CSSOKLCHImpl declares no get_alpha: CSSOKLCH.alpha is not implemented");
        return try CSSOKLCHImpl.get_alpha(instance);
    }

    pub fn set_alpha(instance: *runtime.Instance, value: CSSColorPercent) anyerror!void {
        if (comptime !implemented.set_alpha) @compileError("CSSOKLCHImpl declares no set_alpha: CSSOKLCH.alpha is not implemented");
        try CSSOKLCHImpl.set_alpha(instance, value);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_l = false, // CSSOKLCHImpl.get_l is a NotImplemented stub
        .set_l = false, // CSSOKLCHImpl.set_l is a NotImplemented stub
        .get_c = false, // CSSOKLCHImpl.get_c is a NotImplemented stub
        .set_c = false, // CSSOKLCHImpl.set_c is a NotImplemented stub
        .get_h = false, // CSSOKLCHImpl.get_h is a NotImplemented stub
        .set_h = false, // CSSOKLCHImpl.set_h is a NotImplemented stub
        .get_alpha = false, // CSSOKLCHImpl.get_alpha is a NotImplemented stub
        .set_alpha = false, // CSSOKLCHImpl.set_alpha is a NotImplemented stub
        .call_constructor = @hasDecl(CSSOKLCHImpl, "call_constructor"),
    };
};
