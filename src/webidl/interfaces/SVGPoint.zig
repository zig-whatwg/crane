//! Generated from: svg-geometry-interfaces.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const SVGPointImpl = @import("impls").SVGPoint;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const DOMMatrix2DInit = @import("dictionaries").DOMMatrix2DInit;

pub const SVGPoint = struct {
    pub const Meta = struct {
        pub const name = "SVGPoint";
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
        pub const properties = webidl.exposure.attributes("SVGPoint", implemented, .{
            .{ "x", "get_x", "set_x" },
            .{ "y", "get_y", "set_y" },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "matrixTransform", "call_matrixTransform", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "matrixTransform",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("SVGPoint", implemented, .{
            .{ "x", "get_x", "set_x" },
            .{ "y", "get_y", "set_y" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("SVGPoint", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*SVGPointImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_x = if (implemented.get_x) &get_x else null,
        .get_y = if (implemented.get_y) &get_y else null,

        .set_x = if (implemented.set_x) &set_x else null,
        .set_y = if (implemented.set_y) &set_y else null,

        .call_matrixTransform = if (implemented.call_matrixTransform) &call_matrixTransform else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("SVGPoint has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(SVGPointImpl, "init") and @hasDecl(SVGPointImpl, "initOwn")) @compileError("SVGPointImpl defines both init and initOwn");
        if (comptime @hasDecl(SVGPointImpl, "init")) return SVGPointImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(SVGPointImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try SVGPointImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(SVGPointImpl, "init")) return false;
        if (comptime @hasDecl(SVGPointImpl, "construction_args")) {
            inline for (SVGPointImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(SVGPointImpl, "deinit") and @hasDecl(SVGPointImpl, "deinitOwn")) @compileError("SVGPointImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(SVGPointImpl, "deinit")) return SVGPointImpl.deinit(instance);
        if (comptime @hasDecl(SVGPointImpl, "deinitOwn")) SVGPointImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "SVGPoint")) {
            if (comptime @hasDecl(impls.SVGPoint, "installHooks")) impls.SVGPoint.installHooks();
        }
    }

    pub fn get_x(instance: *runtime.Instance) anyerror!f32 {
        if (comptime !implemented.get_x) @compileError("SVGPointImpl declares no get_x: SVGPoint.x is not implemented");
        return try SVGPointImpl.get_x(instance);
    }

    pub fn set_x(instance: *runtime.Instance, value: f32) anyerror!void {
        if (comptime !implemented.set_x) @compileError("SVGPointImpl declares no set_x: SVGPoint.x is not implemented");
        try SVGPointImpl.set_x(instance, value);
    }

    pub fn get_y(instance: *runtime.Instance) anyerror!f32 {
        if (comptime !implemented.get_y) @compileError("SVGPointImpl declares no get_y: SVGPoint.y is not implemented");
        return try SVGPointImpl.get_y(instance);
    }

    pub fn set_y(instance: *runtime.Instance, value: f32) anyerror!void {
        if (comptime !implemented.set_y) @compileError("SVGPointImpl declares no set_y: SVGPoint.y is not implemented");
        try SVGPointImpl.set_y(instance, value);
    }

    /// Extended attributes: [NewObject]
    pub fn call_matrixTransform(instance: *runtime.Instance, matrix: webidl.Opt(DOMMatrix2DInit)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_matrixTransform) @compileError("SVGPointImpl declares no call_matrixTransform: SVGPoint.matrixTransform is not implemented");
        // [NewObject] - Caller owns the returned object

        return try SVGPointImpl.call_matrixTransform(instance, matrix);
    }

    /// WebIDL `double` and `float` (not `unrestricted`): the values NaN and
    /// the infinities throw a TypeError for (bit i = argument i; an attribute
    /// setter's value is bit 0).
    pub const restricted_floats = .{
        .{ "set_x", 0b1 },
        .{ "set_y", 0b1 },
    };

    /// WebIDL [NewObject] operations: a new platform object per call, which
    /// the binding frees itself when it cannot wrap it.
    pub const new_object_operations = .{
        "call_matrixTransform",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_x = @hasDecl(SVGPointImpl, "get_x"),
        .set_x = @hasDecl(SVGPointImpl, "set_x"),
        .get_y = @hasDecl(SVGPointImpl, "get_y"),
        .set_y = @hasDecl(SVGPointImpl, "set_y"),
        .call_matrixTransform = @hasDecl(SVGPointImpl, "call_matrixTransform"),
    };
};
