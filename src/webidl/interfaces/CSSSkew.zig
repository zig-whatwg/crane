//! Generated from: css-typed-om.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const CSSSkewImpl = @import("impls").CSSSkew;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const CSSTransformComponent = @import("interfaces").CSSTransformComponent;
const CSSNumericValue = @import("interfaces").CSSNumericValue;
const DOMMatrix = @import("interfaces").DOMMatrix;
const DOMString = @import("typedefs").DOMString;

pub const CSSSkew = struct {
    pub const Meta = struct {
        pub const name = "CSSSkew";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = CSSTransformComponent.State;
        pub const ParentInterface = CSSTransformComponent;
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

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("CSSSkew", implemented, .{
            .{ "ax", "get_ax", "set_ax" },
            .{ "ay", "get_ay", "set_ay" },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Methods defined/overridden by this interface
        pub const own_methods = .{};

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{
            "toMatrix",
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("CSSSkew", implemented, .{
            .{ "ax", "get_ax", "set_ax" },
            .{ "ay", "get_ay", "set_ay" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("CSSSkew", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*CSSSkewImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_ax = if (implemented.get_ax) &get_ax else null,
        .get_ay = if (implemented.get_ay) &get_ay else null,

        .set_ax = if (implemented.set_ax) &set_ax else null,
        .set_ay = if (implemented.set_ay) &set_ay else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("CSSSkew has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(CSSSkewImpl, "init") and @hasDecl(CSSSkewImpl, "initOwn")) @compileError("CSSSkewImpl defines both init and initOwn");
        if (comptime @hasDecl(CSSSkewImpl, "init")) return CSSSkewImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(CSSSkewImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try CSSSkewImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(CSSSkewImpl, "init")) return false;
        if (comptime @hasDecl(CSSSkewImpl, "construction_args")) {
            inline for (CSSSkewImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(CSSSkewImpl, "deinit") and @hasDecl(CSSSkewImpl, "deinitOwn")) @compileError("CSSSkewImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(CSSSkewImpl, "deinit")) return CSSSkewImpl.deinit(instance);
        if (comptime @hasDecl(CSSSkewImpl, "deinitOwn")) CSSSkewImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "CSSSkew")) {
            if (comptime @hasDecl(impls.CSSSkew, "installHooks")) impls.CSSSkew.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 2;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context, ax: *runtime.Instance, ay: *runtime.Instance) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("CSSSkewImpl declares no call_constructor: CSSSkew's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(CSSSkewImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try CSSSkewImpl.call_constructor(instance, ax, ay);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try CSSSkewImpl.call_constructor(ctx, ax, ay);
        }
    }

    /// WebIDL interface types: the interface each interface-typed constructor
    /// argument converts to (ConstructorArgs variant - "" for a sole
    /// constructor -, argument index, interface).
    pub const constructor_interface_arguments = .{
        .{ "", 0, "CSSNumericValue" },
        .{ "", 1, "CSSNumericValue" },
    };

    pub fn get_ax(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_ax) @compileError("CSSSkewImpl declares no get_ax: CSSSkew.ax is not implemented");
        return try CSSSkewImpl.get_ax(instance);
    }

    pub fn set_ax(instance: *runtime.Instance, value: *runtime.Instance) anyerror!void {
        if (comptime !implemented.set_ax) @compileError("CSSSkewImpl declares no set_ax: CSSSkew.ax is not implemented");
        try CSSSkewImpl.set_ax(instance, value);
    }

    pub fn get_ay(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_ay) @compileError("CSSSkewImpl declares no get_ay: CSSSkew.ay is not implemented");
        return try CSSSkewImpl.get_ay(instance);
    }

    pub fn set_ay(instance: *runtime.Instance, value: *runtime.Instance) anyerror!void {
        if (comptime !implemented.set_ay) @compileError("CSSSkewImpl declares no set_ay: CSSSkew.ay is not implemented");
        try CSSSkewImpl.set_ay(instance, value);
    }

    /// WebIDL interface types: the interface each interface-typed argument
    /// and attribute value converts to - a TypeError unless the value implements
    /// it (function, argument index - an attribute setter's value is 0 -,
    /// interface; a nullable, sequence or record value by its elements').
    pub const interface_arguments = .{
        .{ "set_ax", 0, "CSSNumericValue" },
        .{ "set_ay", 0, "CSSNumericValue" },
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_ax = @hasDecl(CSSSkewImpl, "get_ax"),
        .set_ax = @hasDecl(CSSSkewImpl, "set_ax"),
        .get_ay = @hasDecl(CSSSkewImpl, "get_ay"),
        .set_ay = @hasDecl(CSSSkewImpl, "set_ay"),
        .call_constructor = @hasDecl(CSSSkewImpl, "call_constructor"),
    };
};
