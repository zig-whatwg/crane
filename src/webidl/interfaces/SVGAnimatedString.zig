//! Generated from: SVG.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const SVGAnimatedStringImpl = @import("impls").SVGAnimatedString;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const TrustedScriptURL = @import("interfaces").TrustedScriptURL;
const DOMString = @import("typedefs").DOMString;

pub const SVGAnimatedString = struct {
    pub const Meta = struct {
        pub const name = "SVGAnimatedString";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("SVGAnimatedString", implemented, .{
            .{ "baseVal", "get_baseVal", "set_baseVal" },
            .{ "animVal", "get_animVal", null },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Methods defined/overridden by this interface
        pub const own_methods = .{};

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("SVGAnimatedString", implemented, .{
            .{ "baseVal", "get_baseVal", "set_baseVal" },
            .{ "animVal", "get_animVal", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("SVGAnimatedString", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*SVGAnimatedStringImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_animVal = if (implemented.get_animVal) &get_animVal else null,
        .get_baseVal = if (implemented.get_baseVal) &get_baseVal else null,

        .set_baseVal = if (implemented.set_baseVal) &set_baseVal else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("SVGAnimatedString has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(SVGAnimatedStringImpl, "init") and @hasDecl(SVGAnimatedStringImpl, "initOwn")) @compileError("SVGAnimatedStringImpl defines both init and initOwn");
        if (comptime @hasDecl(SVGAnimatedStringImpl, "init")) return SVGAnimatedStringImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(SVGAnimatedStringImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try SVGAnimatedStringImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(SVGAnimatedStringImpl, "init")) return false;
        if (comptime @hasDecl(SVGAnimatedStringImpl, "construction_args")) {
            inline for (SVGAnimatedStringImpl.construction_args) |arg| {
                if (comptime std.mem.eql(u8, arg, name)) return true;
            }
        }
        return false;
    }

    /// The vtable's destructor: the destruction chain.
    pub fn deinit(instance: *runtime.Instance) void {
        deinitChain(instance);
    }

    /// The destruction chain: the impl's own part (`deinitOwn`), then the
    /// parent interface's - construction in reverse. An impl that still
    /// defines `deinit` chains by hand.
    pub inline fn deinitChain(instance: *runtime.Instance) void {
        if (comptime @hasDecl(SVGAnimatedStringImpl, "deinit") and @hasDecl(SVGAnimatedStringImpl, "deinitOwn")) @compileError("SVGAnimatedStringImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(SVGAnimatedStringImpl, "deinit")) return SVGAnimatedStringImpl.deinit(instance);
        if (comptime @hasDecl(SVGAnimatedStringImpl, "deinitOwn")) SVGAnimatedStringImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "SVGAnimatedString")) {
            if (comptime @hasDecl(impls.SVGAnimatedString, "installHooks")) impls.SVGAnimatedString.installHooks();
        }
    }

    pub fn get_baseVal(instance: *runtime.Instance) anyerror!DOMString {
        if (comptime !implemented.get_baseVal) @compileError("SVGAnimatedStringImpl declares no get_baseVal: SVGAnimatedString.baseVal is not implemented");
        return try SVGAnimatedStringImpl.get_baseVal(instance);
    }

    pub fn set_baseVal(instance: *runtime.Instance, value: typedefs.DOMStringOrTrustedScriptURL) anyerror!void {
        if (comptime !implemented.set_baseVal) @compileError("SVGAnimatedStringImpl declares no set_baseVal: SVGAnimatedString.baseVal is not implemented");
        try SVGAnimatedStringImpl.set_baseVal(instance, value);
    }

    pub fn get_animVal(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_animVal) @compileError("SVGAnimatedStringImpl declares no get_animVal: SVGAnimatedString.animVal is not implemented");
        return try SVGAnimatedStringImpl.get_animVal(instance);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_baseVal = @hasDecl(SVGAnimatedStringImpl, "get_baseVal"),
        .set_baseVal = @hasDecl(SVGAnimatedStringImpl, "set_baseVal"),
        .get_animVal = @hasDecl(SVGAnimatedStringImpl, "get_animVal"),
    };
};
