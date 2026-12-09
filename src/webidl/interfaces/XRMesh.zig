//! Generated from: real-world-meshing.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const XRMeshImpl = @import("impls").XRMesh;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const DOMHighResTimeStamp = @import("typedefs").DOMHighResTimeStamp;
const DOMString = @import("typedefs").DOMString;
const XRSpace = @import("interfaces").XRSpace;

pub const XRMesh = struct {
    pub const Meta = struct {
        pub const name = "XRMesh";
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

        /// Globals with no interface object for this interface (golden rule 2:
        /// src/webidl/codegen/interface_object_removals.zig); "*" is every global.
        pub const no_interface_object_in = .{"*"};

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("XRMesh", implemented, .{
            .{ "meshSpace", "get_meshSpace", null },
            .{ "vertices", "get_vertices", null },
            .{ "indices", "get_indices", null },
            .{ "lastChangedTime", "get_lastChangedTime", null },
            .{ "semanticLabel", "get_semanticLabel", null },
        });

        /// [SameObject] attributes whose child the owner keeps (in its State, its rare
        /// data or its impl): the binding ties the child's wrapper to the owner's.
        pub const same_object_attributes = .{
            "meshSpace",
        };

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Methods defined/overridden by this interface
        pub const own_methods = .{};

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("XRMesh", implemented, .{
            .{ "meshSpace", "get_meshSpace", null },
            .{ "vertices", "get_vertices", null },
            .{ "indices", "get_indices", null },
            .{ "lastChangedTime", "get_lastChangedTime", null },
            .{ "semanticLabel", "get_semanticLabel", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("XRMesh", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            cached_meshSpace: ?*runtime.Instance = null,
            _internal: ?*XRMeshImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_indices = if (implemented.get_indices) &get_indices else null,
        .get_lastChangedTime = if (implemented.get_lastChangedTime) &get_lastChangedTime else null,
        .get_meshSpace = if (implemented.get_meshSpace) &get_meshSpace else null,
        .get_semanticLabel = if (implemented.get_semanticLabel) &get_semanticLabel else null,
        .get_vertices = if (implemented.get_vertices) &get_vertices else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("XRMesh has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(XRMeshImpl, "init") and @hasDecl(XRMeshImpl, "initOwn")) @compileError("XRMeshImpl defines both init and initOwn");
        if (comptime @hasDecl(XRMeshImpl, "init")) return XRMeshImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(XRMeshImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try XRMeshImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(XRMeshImpl, "init")) return false;
        if (comptime @hasDecl(XRMeshImpl, "construction_args")) {
            inline for (XRMeshImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(XRMeshImpl, "deinit") and @hasDecl(XRMeshImpl, "deinitOwn")) @compileError("XRMeshImpl defines both deinit and deinitOwn");
        @import("dom").same_object_cache.end(State, instance);
        if (comptime @hasDecl(XRMeshImpl, "deinit")) return XRMeshImpl.deinit(instance);
        if (comptime @hasDecl(XRMeshImpl, "deinitOwn")) XRMeshImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "XRMesh")) {
            if (comptime @hasDecl(impls.XRMesh, "installHooks")) impls.XRMesh.installHooks();
        }
    }

    /// Extended attributes: [SameObject]
    pub fn get_meshSpace(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_meshSpace) @compileError("XRMeshImpl declares no get_meshSpace: XRMesh.meshSpace is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_meshSpace) |cached| {
            return cached;
        }
        const value = try XRMeshImpl.get_meshSpace(instance);
        try @import("dom").same_object_cache.made(instance, value, "meshSpace", .impl_keeps);
        state.own.cached_meshSpace = value;
        return value;
    }

    pub fn get_vertices(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.get_vertices) @compileError("XRMeshImpl declares no get_vertices: XRMesh.vertices is not implemented");
        return try XRMeshImpl.get_vertices(instance);
    }

    pub fn get_indices(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.get_indices) @compileError("XRMeshImpl declares no get_indices: XRMesh.indices is not implemented");
        return try XRMeshImpl.get_indices(instance);
    }

    pub fn get_lastChangedTime(instance: *runtime.Instance) anyerror!DOMHighResTimeStamp {
        if (comptime !implemented.get_lastChangedTime) @compileError("XRMeshImpl declares no get_lastChangedTime: XRMesh.lastChangedTime is not implemented");
        return try XRMeshImpl.get_lastChangedTime(instance);
    }

    pub fn get_semanticLabel(instance: *runtime.Instance) anyerror!?runtime.DOMString {
        if (comptime !implemented.get_semanticLabel) @compileError("XRMeshImpl declares no get_semanticLabel: XRMesh.semanticLabel is not implemented");
        return try XRMeshImpl.get_semanticLabel(instance);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_meshSpace = false, // XRMeshImpl.get_meshSpace is a NotImplemented stub
        .get_vertices = false, // XRMeshImpl.get_vertices is a NotImplemented stub
        .get_indices = false, // XRMeshImpl.get_indices is a NotImplemented stub
        .get_lastChangedTime = false, // XRMeshImpl.get_lastChangedTime is a NotImplemented stub
        .get_semanticLabel = @hasDecl(XRMeshImpl, "get_semanticLabel"),
    };
};
