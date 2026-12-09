//! Generated from: webxr.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const XRRigidTransformImpl = @import("impls").XRRigidTransform;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const DOMPointInit = @import("dictionaries").DOMPointInit;
const DOMPointReadOnly = @import("interfaces").DOMPointReadOnly;

pub const XRRigidTransform = struct {
    pub const Meta = struct {
        pub const name = "XRRigidTransform";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "SecureContext" },
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("XRRigidTransform", implemented, .{
            .{ "position", "get_position", null },
            .{ "orientation", "get_orientation", null },
            .{ "matrix", "get_matrix", null },
            .{ "inverse", "get_inverse", null },
        });

        /// [SameObject] attributes whose child the owner keeps (in its State, its rare
        /// data or its impl): the binding ties the child's wrapper to the owner's.
        pub const same_object_attributes = .{
            "position",
            "orientation",
            "inverse",
        };

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Methods defined/overridden by this interface
        pub const own_methods = .{};

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("XRRigidTransform", implemented, .{
            .{ "position", "get_position", null },
            .{ "orientation", "get_orientation", null },
            .{ "matrix", "get_matrix", null },
            .{ "inverse", "get_inverse", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("XRRigidTransform", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            cached_position: ?*runtime.Instance = null,
            cached_orientation: ?*runtime.Instance = null,
            cached_inverse: ?*runtime.Instance = null,
            _internal: ?*XRRigidTransformImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_inverse = if (implemented.get_inverse) &get_inverse else null,
        .get_matrix = if (implemented.get_matrix) &get_matrix else null,
        .get_orientation = if (implemented.get_orientation) &get_orientation else null,
        .get_position = if (implemented.get_position) &get_position else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("XRRigidTransform has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(XRRigidTransformImpl, "init") and @hasDecl(XRRigidTransformImpl, "initOwn")) @compileError("XRRigidTransformImpl defines both init and initOwn");
        if (comptime @hasDecl(XRRigidTransformImpl, "init")) return XRRigidTransformImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(XRRigidTransformImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try XRRigidTransformImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(XRRigidTransformImpl, "init")) return false;
        if (comptime @hasDecl(XRRigidTransformImpl, "construction_args")) {
            inline for (XRRigidTransformImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(XRRigidTransformImpl, "deinit") and @hasDecl(XRRigidTransformImpl, "deinitOwn")) @compileError("XRRigidTransformImpl defines both deinit and deinitOwn");
        @import("dom").same_object_cache.end(State, instance);
        if (comptime @hasDecl(XRRigidTransformImpl, "deinit")) return XRRigidTransformImpl.deinit(instance);
        if (comptime @hasDecl(XRRigidTransformImpl, "deinitOwn")) XRRigidTransformImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "XRRigidTransform")) {
            if (comptime @hasDecl(impls.XRRigidTransform, "installHooks")) impls.XRRigidTransform.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 0;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context, position: webidl.Opt(DOMPointInit), orientation: webidl.Opt(DOMPointInit)) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("XRRigidTransformImpl declares no call_constructor: XRRigidTransform's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(XRRigidTransformImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try XRRigidTransformImpl.call_constructor(instance, position, orientation);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try XRRigidTransformImpl.call_constructor(ctx, position, orientation);
        }
    }

    /// Extended attributes: [SameObject]
    pub fn get_position(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_position) @compileError("XRRigidTransformImpl declares no get_position: XRRigidTransform.position is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_position) |cached| {
            return cached;
        }
        const value = try XRRigidTransformImpl.get_position(instance);
        try @import("dom").same_object_cache.made(instance, value, "position", .impl_keeps);
        state.own.cached_position = value;
        return value;
    }

    /// Extended attributes: [SameObject]
    pub fn get_orientation(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_orientation) @compileError("XRRigidTransformImpl declares no get_orientation: XRRigidTransform.orientation is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_orientation) |cached| {
            return cached;
        }
        const value = try XRRigidTransformImpl.get_orientation(instance);
        try @import("dom").same_object_cache.made(instance, value, "orientation", .impl_keeps);
        state.own.cached_orientation = value;
        return value;
    }

    pub fn get_matrix(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.get_matrix) @compileError("XRRigidTransformImpl declares no get_matrix: XRRigidTransform.matrix is not implemented");
        return try XRRigidTransformImpl.get_matrix(instance);
    }

    /// Extended attributes: [SameObject]
    pub fn get_inverse(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_inverse) @compileError("XRRigidTransformImpl declares no get_inverse: XRRigidTransform.inverse is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_inverse) |cached| {
            return cached;
        }
        const value = try XRRigidTransformImpl.get_inverse(instance);
        try @import("dom").same_object_cache.made(instance, value, "inverse", .impl_keeps);
        state.own.cached_inverse = value;
        return value;
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_position = false, // XRRigidTransformImpl.get_position is a NotImplemented stub
        .get_orientation = false, // XRRigidTransformImpl.get_orientation is a NotImplemented stub
        .get_matrix = false, // XRRigidTransformImpl.get_matrix is a NotImplemented stub
        .get_inverse = false, // XRRigidTransformImpl.get_inverse is a NotImplemented stub
        .call_constructor = @hasDecl(XRRigidTransformImpl, "call_constructor"),
    };
};
