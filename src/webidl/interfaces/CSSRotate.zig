//! Generated from: css-typed-om.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const CSSRotateImpl = @import("impls").CSSRotate;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const CSSTransformComponent = @import("interfaces").CSSTransformComponent;
const CSSNumericValue = @import("interfaces").CSSNumericValue;
const CSSNumberish = @import("typedefs").CSSNumberish;
const DOMMatrix = @import("interfaces").DOMMatrix;
const DOMString = @import("typedefs").DOMString;

pub const CSSRotate = struct {
    pub const Meta = struct {
        pub const name = "CSSRotate";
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
        pub const properties = webidl.exposure.attributes("CSSRotate", implemented, .{
            .{ "x", "get_x", "set_x" },
            .{ "y", "get_y", "set_y" },
            .{ "z", "get_z", "set_z" },
            .{ "angle", "get_angle", "set_angle" },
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
        pub const eager_properties = webidl.exposure.attributes("CSSRotate", implemented, .{
            .{ "x", "get_x", "set_x" },
            .{ "y", "get_y", "set_y" },
            .{ "z", "get_z", "set_z" },
            .{ "angle", "get_angle", "set_angle" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("CSSRotate", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*CSSRotateImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_angle = if (implemented.get_angle) &get_angle else null,
        .get_x = if (implemented.get_x) &get_x else null,
        .get_y = if (implemented.get_y) &get_y else null,
        .get_z = if (implemented.get_z) &get_z else null,

        .set_angle = if (implemented.set_angle) &set_angle else null,
        .set_x = if (implemented.set_x) &set_x else null,
        .set_y = if (implemented.set_y) &set_y else null,
        .set_z = if (implemented.set_z) &set_z else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("CSSRotate has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(CSSRotateImpl, "init") and @hasDecl(CSSRotateImpl, "initOwn")) @compileError("CSSRotateImpl defines both init and initOwn");
        if (comptime @hasDecl(CSSRotateImpl, "init")) return CSSRotateImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(CSSRotateImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try CSSRotateImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(CSSRotateImpl, "init")) return false;
        if (comptime @hasDecl(CSSRotateImpl, "construction_args")) {
            inline for (CSSRotateImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(CSSRotateImpl, "deinit") and @hasDecl(CSSRotateImpl, "deinitOwn")) @compileError("CSSRotateImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(CSSRotateImpl, "deinit")) return CSSRotateImpl.deinit(instance);
        if (comptime @hasDecl(CSSRotateImpl, "deinitOwn")) CSSRotateImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "CSSRotate")) {
            if (comptime @hasDecl(impls.CSSRotate, "installHooks")) impls.CSSRotate.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 1;

    /// Arguments for constructor (WebIDL overloading)
    pub const ConstructorArgs = union(enum) {
        /// constructor(angle)
        CSSNumericValue: *runtime.Instance,
        /// constructor(x, y, z, angle)
        CSSNumberish_CSSNumberish_CSSNumberish_CSSNumericValue: struct {
            pub const webidl_arguments = true;
            x: CSSNumberish,
            y: CSSNumberish,
            z: CSSNumberish,
            angle: *runtime.Instance,
        },
    };

    /// WebIDL overload set of the constructor: one entry per variant of
    /// ConstructorArgs, in its order, for the overload resolution algorithm
    /// (webidl.overload_resolution) the binding runs to pick the variant.
    pub const constructor_overloads = &[_]webidl.overload_resolution.Overload{
        .{ .function = "CSSNumericValue", .args = &.{.{ .kinds = &.{(if (@hasDecl(@import("interfaces"), "CSSNumericValue")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").CSSNumericValue.State) } else .other)} }} },
        .{ .function = "CSSNumberish_CSSNumberish_CSSNumberish_CSSNumericValue", .args = &.{ .{ .kinds = &.{ .numeric, (if (@hasDecl(@import("interfaces"), "CSSNumericValue")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").CSSNumericValue.State) } else .other) } }, .{ .kinds = &.{ .numeric, (if (@hasDecl(@import("interfaces"), "CSSNumericValue")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").CSSNumericValue.State) } else .other) } }, .{ .kinds = &.{ .numeric, (if (@hasDecl(@import("interfaces"), "CSSNumericValue")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").CSSNumericValue.State) } else .other) } }, .{ .kinds = &.{(if (@hasDecl(@import("interfaces"), "CSSNumericValue")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").CSSNumericValue.State) } else .other)} } } },
    };

    /// WebIDL constructor (overloaded)
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context, args: ConstructorArgs) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("CSSRotateImpl declares no call_constructor: CSSRotate's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(CSSRotateImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try CSSRotateImpl.call_constructor(instance, args);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try CSSRotateImpl.call_constructor(ctx, args);
        }
    }

    /// WebIDL interface types: the interface each interface-typed constructor
    /// argument converts to (ConstructorArgs variant - "" for a sole
    /// constructor -, argument index, interface).
    pub const constructor_interface_arguments = .{
        .{ "CSSNumericValue", 0, "CSSNumericValue" },
        .{ "CSSNumberish_CSSNumberish_CSSNumberish_CSSNumericValue", 3, "CSSNumericValue" },
    };

    pub fn get_x(instance: *runtime.Instance) anyerror!CSSNumberish {
        if (comptime !implemented.get_x) @compileError("CSSRotateImpl declares no get_x: CSSRotate.x is not implemented");
        return try CSSRotateImpl.get_x(instance);
    }

    pub fn set_x(instance: *runtime.Instance, value: CSSNumberish) anyerror!void {
        if (comptime !implemented.set_x) @compileError("CSSRotateImpl declares no set_x: CSSRotate.x is not implemented");
        try CSSRotateImpl.set_x(instance, value);
    }

    pub fn get_y(instance: *runtime.Instance) anyerror!CSSNumberish {
        if (comptime !implemented.get_y) @compileError("CSSRotateImpl declares no get_y: CSSRotate.y is not implemented");
        return try CSSRotateImpl.get_y(instance);
    }

    pub fn set_y(instance: *runtime.Instance, value: CSSNumberish) anyerror!void {
        if (comptime !implemented.set_y) @compileError("CSSRotateImpl declares no set_y: CSSRotate.y is not implemented");
        try CSSRotateImpl.set_y(instance, value);
    }

    pub fn get_z(instance: *runtime.Instance) anyerror!CSSNumberish {
        if (comptime !implemented.get_z) @compileError("CSSRotateImpl declares no get_z: CSSRotate.z is not implemented");
        return try CSSRotateImpl.get_z(instance);
    }

    pub fn set_z(instance: *runtime.Instance, value: CSSNumberish) anyerror!void {
        if (comptime !implemented.set_z) @compileError("CSSRotateImpl declares no set_z: CSSRotate.z is not implemented");
        try CSSRotateImpl.set_z(instance, value);
    }

    pub fn get_angle(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_angle) @compileError("CSSRotateImpl declares no get_angle: CSSRotate.angle is not implemented");
        return try CSSRotateImpl.get_angle(instance);
    }

    pub fn set_angle(instance: *runtime.Instance, value: *runtime.Instance) anyerror!void {
        if (comptime !implemented.set_angle) @compileError("CSSRotateImpl declares no set_angle: CSSRotate.angle is not implemented");
        try CSSRotateImpl.set_angle(instance, value);
    }

    /// WebIDL interface types: the interface each interface-typed argument
    /// and attribute value converts to - a TypeError unless the value implements
    /// it (function, argument index - an attribute setter's value is 0 -,
    /// interface; a nullable, sequence or record value by its elements').
    pub const interface_arguments = .{
        .{ "set_angle", 0, "CSSNumericValue" },
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_x = @hasDecl(CSSRotateImpl, "get_x"),
        .set_x = @hasDecl(CSSRotateImpl, "set_x"),
        .get_y = @hasDecl(CSSRotateImpl, "get_y"),
        .set_y = @hasDecl(CSSRotateImpl, "set_y"),
        .get_z = @hasDecl(CSSRotateImpl, "get_z"),
        .set_z = @hasDecl(CSSRotateImpl, "set_z"),
        .get_angle = @hasDecl(CSSRotateImpl, "get_angle"),
        .set_angle = @hasDecl(CSSRotateImpl, "set_angle"),
        .call_constructor = @hasDecl(CSSRotateImpl, "call_constructor"),
    };
};
