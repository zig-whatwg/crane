//! Generated from: css-typed-om.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const CSSHSLImpl = @import("impls").CSSHSL;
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

pub const CSSHSL = struct {
    pub const Meta = struct {
        pub const name = "CSSHSL";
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
        pub const properties = webidl.exposure.attributes("CSSHSL", implemented, .{
            .{ "h", "get_h", "set_h" },
            .{ "s", "get_s", "set_s" },
            .{ "l", "get_l", "set_l" },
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
        pub const eager_properties = webidl.exposure.attributes("CSSHSL", implemented, .{
            .{ "h", "get_h", "set_h" },
            .{ "s", "get_s", "set_s" },
            .{ "l", "get_l", "set_l" },
            .{ "alpha", "get_alpha", "set_alpha" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("CSSHSL", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*CSSHSLImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_alpha = if (implemented.get_alpha) &get_alpha else null,
        .get_h = if (implemented.get_h) &get_h else null,
        .get_l = if (implemented.get_l) &get_l else null,
        .get_s = if (implemented.get_s) &get_s else null,

        .set_alpha = if (implemented.set_alpha) &set_alpha else null,
        .set_h = if (implemented.set_h) &set_h else null,
        .set_l = if (implemented.set_l) &set_l else null,
        .set_s = if (implemented.set_s) &set_s else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("CSSHSL has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(CSSHSLImpl, "init") and @hasDecl(CSSHSLImpl, "initOwn")) @compileError("CSSHSLImpl defines both init and initOwn");
        if (comptime @hasDecl(CSSHSLImpl, "init")) return CSSHSLImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(CSSHSLImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try CSSHSLImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(CSSHSLImpl, "init")) return false;
        if (comptime @hasDecl(CSSHSLImpl, "construction_args")) {
            inline for (CSSHSLImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(CSSHSLImpl, "deinit") and @hasDecl(CSSHSLImpl, "deinitOwn")) @compileError("CSSHSLImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(CSSHSLImpl, "deinit")) return CSSHSLImpl.deinit(instance);
        if (comptime @hasDecl(CSSHSLImpl, "deinitOwn")) CSSHSLImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "CSSHSL")) {
            if (comptime @hasDecl(impls.CSSHSL, "installHooks")) impls.CSSHSL.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 3;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context, h: CSSColorAngle, s: CSSColorPercent, l: CSSColorPercent, alpha: webidl.Opt(CSSColorPercent)) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("CSSHSLImpl declares no call_constructor: CSSHSL's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(CSSHSLImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try CSSHSLImpl.call_constructor(instance, h, s, l, alpha);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try CSSHSLImpl.call_constructor(ctx, h, s, l, alpha);
        }
    }

    pub fn get_h(instance: *runtime.Instance) anyerror!CSSColorAngle {
        if (comptime !implemented.get_h) @compileError("CSSHSLImpl declares no get_h: CSSHSL.h is not implemented");
        return try CSSHSLImpl.get_h(instance);
    }

    pub fn set_h(instance: *runtime.Instance, value: CSSColorAngle) anyerror!void {
        if (comptime !implemented.set_h) @compileError("CSSHSLImpl declares no set_h: CSSHSL.h is not implemented");
        try CSSHSLImpl.set_h(instance, value);
    }

    pub fn get_s(instance: *runtime.Instance) anyerror!CSSColorPercent {
        if (comptime !implemented.get_s) @compileError("CSSHSLImpl declares no get_s: CSSHSL.s is not implemented");
        return try CSSHSLImpl.get_s(instance);
    }

    pub fn set_s(instance: *runtime.Instance, value: CSSColorPercent) anyerror!void {
        if (comptime !implemented.set_s) @compileError("CSSHSLImpl declares no set_s: CSSHSL.s is not implemented");
        try CSSHSLImpl.set_s(instance, value);
    }

    pub fn get_l(instance: *runtime.Instance) anyerror!CSSColorPercent {
        if (comptime !implemented.get_l) @compileError("CSSHSLImpl declares no get_l: CSSHSL.l is not implemented");
        return try CSSHSLImpl.get_l(instance);
    }

    pub fn set_l(instance: *runtime.Instance, value: CSSColorPercent) anyerror!void {
        if (comptime !implemented.set_l) @compileError("CSSHSLImpl declares no set_l: CSSHSL.l is not implemented");
        try CSSHSLImpl.set_l(instance, value);
    }

    pub fn get_alpha(instance: *runtime.Instance) anyerror!CSSColorPercent {
        if (comptime !implemented.get_alpha) @compileError("CSSHSLImpl declares no get_alpha: CSSHSL.alpha is not implemented");
        return try CSSHSLImpl.get_alpha(instance);
    }

    pub fn set_alpha(instance: *runtime.Instance, value: CSSColorPercent) anyerror!void {
        if (comptime !implemented.set_alpha) @compileError("CSSHSLImpl declares no set_alpha: CSSHSL.alpha is not implemented");
        try CSSHSLImpl.set_alpha(instance, value);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_h = false, // CSSHSLImpl.get_h is a NotImplemented stub
        .set_h = false, // CSSHSLImpl.set_h is a NotImplemented stub
        .get_s = false, // CSSHSLImpl.get_s is a NotImplemented stub
        .set_s = false, // CSSHSLImpl.set_s is a NotImplemented stub
        .get_l = false, // CSSHSLImpl.get_l is a NotImplemented stub
        .set_l = false, // CSSHSLImpl.set_l is a NotImplemented stub
        .get_alpha = false, // CSSHSLImpl.get_alpha is a NotImplemented stub
        .set_alpha = false, // CSSHSLImpl.set_alpha is a NotImplemented stub
        .call_constructor = @hasDecl(CSSHSLImpl, "call_constructor"),
    };
};
