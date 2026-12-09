//! Generated from: css-color-5.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const CSSColorProfileRuleImpl = @import("impls").CSSColorProfileRule;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const CSSRule = @import("interfaces").CSSRule;
const CSSStyleSheet = @import("interfaces").CSSStyleSheet;
const CSSOMString = @import("typedefs").CSSOMString;

pub const CSSColorProfileRule = struct {
    pub const Meta = struct {
        pub const name = "CSSColorProfileRule";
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

        /// Globals with no interface object for this interface (golden rule 2:
        /// src/webidl/codegen/interface_object_removals.zig); "*" is every global.
        pub const no_interface_object_in = .{"*"};

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("CSSColorProfileRule", implemented, .{
            .{ "name", "get_name", null },
            .{ "src", "get_src", null },
            .{ "renderingIntent", "get_renderingIntent", null },
            .{ "components", "get_components", null },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Methods defined/overridden by this interface
        pub const own_methods = .{};

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("CSSColorProfileRule", implemented, .{
            .{ "name", "get_name", null },
            .{ "src", "get_src", null },
            .{ "renderingIntent", "get_renderingIntent", null },
            .{ "components", "get_components", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("CSSColorProfileRule", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*CSSColorProfileRuleImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_components = if (implemented.get_components) &get_components else null,
        .get_name = if (implemented.get_name) &get_name else null,
        .get_renderingIntent = if (implemented.get_renderingIntent) &get_renderingIntent else null,
        .get_src = if (implemented.get_src) &get_src else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("CSSColorProfileRule has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(CSSColorProfileRuleImpl, "init") and @hasDecl(CSSColorProfileRuleImpl, "initOwn")) @compileError("CSSColorProfileRuleImpl defines both init and initOwn");
        if (comptime @hasDecl(CSSColorProfileRuleImpl, "init")) return CSSColorProfileRuleImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(CSSColorProfileRuleImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try CSSColorProfileRuleImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(CSSColorProfileRuleImpl, "init")) return false;
        if (comptime @hasDecl(CSSColorProfileRuleImpl, "construction_args")) {
            inline for (CSSColorProfileRuleImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(CSSColorProfileRuleImpl, "deinit") and @hasDecl(CSSColorProfileRuleImpl, "deinitOwn")) @compileError("CSSColorProfileRuleImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(CSSColorProfileRuleImpl, "deinit")) return CSSColorProfileRuleImpl.deinit(instance);
        if (comptime @hasDecl(CSSColorProfileRuleImpl, "deinitOwn")) CSSColorProfileRuleImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "CSSColorProfileRule")) {
            if (comptime @hasDecl(impls.CSSColorProfileRule, "installHooks")) impls.CSSColorProfileRule.installHooks();
        }
    }

    pub fn get_name(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_name) @compileError("CSSColorProfileRuleImpl declares no get_name: CSSColorProfileRule.name is not implemented");
        return try CSSColorProfileRuleImpl.get_name(instance);
    }

    pub fn get_src(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_src) @compileError("CSSColorProfileRuleImpl declares no get_src: CSSColorProfileRule.src is not implemented");
        return try CSSColorProfileRuleImpl.get_src(instance);
    }

    pub fn get_renderingIntent(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_renderingIntent) @compileError("CSSColorProfileRuleImpl declares no get_renderingIntent: CSSColorProfileRule.renderingIntent is not implemented");
        return try CSSColorProfileRuleImpl.get_renderingIntent(instance);
    }

    pub fn get_components(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_components) @compileError("CSSColorProfileRuleImpl declares no get_components: CSSColorProfileRule.components is not implemented");
        return try CSSColorProfileRuleImpl.get_components(instance);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_name = false, // CSSColorProfileRuleImpl.get_name is a NotImplemented stub
        .get_src = false, // CSSColorProfileRuleImpl.get_src is a NotImplemented stub
        .get_renderingIntent = false, // CSSColorProfileRuleImpl.get_renderingIntent is a NotImplemented stub
        .get_components = false, // CSSColorProfileRuleImpl.get_components is a NotImplemented stub
    };
};
