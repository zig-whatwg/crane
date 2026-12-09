//! Generated from: css-typed-om.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const CSSColorImpl = @import("impls").CSSColor;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const CSSColorValue = @import("interfaces").CSSColorValue;
const CSSKeywordish = @import("typedefs").CSSKeywordish;
const CSSColorPercent = @import("typedefs").CSSColorPercent;
const CSSStyleValue = @import("interfaces").CSSStyleValue;
const CSSColorValueOrCSSStyleValue = @import("typedefs").CSSColorValueOrCSSStyleValue;
const CSSNumberish = @import("typedefs").CSSNumberish;
const USVString = @import("typedefs").USVString;
const DOMString = @import("typedefs").DOMString;

pub const CSSColor = struct {
    pub const Meta = struct {
        pub const name = "CSSColor";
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
        pub const properties = webidl.exposure.attributes("CSSColor", implemented, .{
            .{ "colorSpace", "get_colorSpace", "set_colorSpace" },
            .{ "channels", "get_channels", "set_channels" },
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
        pub const eager_properties = webidl.exposure.attributes("CSSColor", implemented, .{
            .{ "colorSpace", "get_colorSpace", "set_colorSpace" },
            .{ "channels", "get_channels", "set_channels" },
            .{ "alpha", "get_alpha", "set_alpha" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("CSSColor", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*CSSColorImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_alpha = if (implemented.get_alpha) &get_alpha else null,
        .get_channels = if (implemented.get_channels) &get_channels else null,
        .get_colorSpace = if (implemented.get_colorSpace) &get_colorSpace else null,

        .set_alpha = if (implemented.set_alpha) &set_alpha else null,
        .set_channels = if (implemented.set_channels) &set_channels else null,
        .set_colorSpace = if (implemented.set_colorSpace) &set_colorSpace else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("CSSColor has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(CSSColorImpl, "init") and @hasDecl(CSSColorImpl, "initOwn")) @compileError("CSSColorImpl defines both init and initOwn");
        if (comptime @hasDecl(CSSColorImpl, "init")) return CSSColorImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(CSSColorImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try CSSColorImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(CSSColorImpl, "init")) return false;
        if (comptime @hasDecl(CSSColorImpl, "construction_args")) {
            inline for (CSSColorImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(CSSColorImpl, "deinit") and @hasDecl(CSSColorImpl, "deinitOwn")) @compileError("CSSColorImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(CSSColorImpl, "deinit")) return CSSColorImpl.deinit(instance);
        if (comptime @hasDecl(CSSColorImpl, "deinitOwn")) CSSColorImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "CSSColor")) {
            if (comptime @hasDecl(impls.CSSColor, "installHooks")) impls.CSSColor.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 2;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context, colorSpace: CSSKeywordish, channels: runtime.JSValue, alpha: webidl.Opt(CSSNumberish)) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("CSSColorImpl declares no call_constructor: CSSColor's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(CSSColorImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try CSSColorImpl.call_constructor(instance, colorSpace, channels, alpha);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try CSSColorImpl.call_constructor(ctx, colorSpace, channels, alpha);
        }
    }

    pub fn get_colorSpace(instance: *runtime.Instance) anyerror!CSSKeywordish {
        if (comptime !implemented.get_colorSpace) @compileError("CSSColorImpl declares no get_colorSpace: CSSColor.colorSpace is not implemented");
        return try CSSColorImpl.get_colorSpace(instance);
    }

    pub fn set_colorSpace(instance: *runtime.Instance, value: CSSKeywordish) anyerror!void {
        if (comptime !implemented.set_colorSpace) @compileError("CSSColorImpl declares no set_colorSpace: CSSColor.colorSpace is not implemented");
        try CSSColorImpl.set_colorSpace(instance, value);
    }

    pub fn get_channels(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.get_channels) @compileError("CSSColorImpl declares no get_channels: CSSColor.channels is not implemented");
        return try CSSColorImpl.get_channels(instance);
    }

    pub fn set_channels(instance: *runtime.Instance, value: runtime.JSValue) anyerror!void {
        if (comptime !implemented.set_channels) @compileError("CSSColorImpl declares no set_channels: CSSColor.channels is not implemented");
        try CSSColorImpl.set_channels(instance, value);
    }

    pub fn get_alpha(instance: *runtime.Instance) anyerror!CSSNumberish {
        if (comptime !implemented.get_alpha) @compileError("CSSColorImpl declares no get_alpha: CSSColor.alpha is not implemented");
        return try CSSColorImpl.get_alpha(instance);
    }

    pub fn set_alpha(instance: *runtime.Instance, value: CSSNumberish) anyerror!void {
        if (comptime !implemented.set_alpha) @compileError("CSSColorImpl declares no set_alpha: CSSColor.alpha is not implemented");
        try CSSColorImpl.set_alpha(instance, value);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_colorSpace = false, // CSSColorImpl.get_colorSpace is a NotImplemented stub
        .set_colorSpace = false, // CSSColorImpl.set_colorSpace is a NotImplemented stub
        .get_channels = false, // CSSColorImpl.get_channels is a NotImplemented stub
        .set_channels = false, // CSSColorImpl.set_channels is a NotImplemented stub
        .get_alpha = false, // CSSColorImpl.get_alpha is a NotImplemented stub
        .set_alpha = false, // CSSColorImpl.set_alpha is a NotImplemented stub
        .call_constructor = @hasDecl(CSSColorImpl, "call_constructor"),
    };
};
