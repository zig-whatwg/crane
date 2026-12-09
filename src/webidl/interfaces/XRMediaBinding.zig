//! Generated from: webxrlayers.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const XRMediaBindingImpl = @import("impls").XRMediaBinding;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const HTMLVideoElement = @import("interfaces").HTMLVideoElement;
const XRMediaCylinderLayerInit = @import("dictionaries").XRMediaCylinderLayerInit;
const XREquirectLayer = @import("interfaces").XREquirectLayer;
const XRMediaQuadLayerInit = @import("dictionaries").XRMediaQuadLayerInit;
const XRCylinderLayer = @import("interfaces").XRCylinderLayer;
const XRSession = @import("interfaces").XRSession;
const XRQuadLayer = @import("interfaces").XRQuadLayer;
const XRMediaEquirectLayerInit = @import("dictionaries").XRMediaEquirectLayerInit;

pub const XRMediaBinding = struct {
    pub const Meta = struct {
        pub const name = "XRMediaBinding";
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
        pub const properties = webidl.exposure.attributes("XRMediaBinding", implemented, .{});

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "createQuadLayer", "call_createQuadLayer", 1 },
            .{ "createCylinderLayer", "call_createCylinderLayer", 1 },
            .{ "createEquirectLayer", "call_createEquirectLayer", 1 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "createQuadLayer",
            "createCylinderLayer",
            "createEquirectLayer",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("XRMediaBinding", implemented, .{});

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("XRMediaBinding", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*XRMediaBindingImpl.InternalState = null,
        },
    );

    const delegates = .{
        .call_createCylinderLayer = if (implemented.call_createCylinderLayer) &call_createCylinderLayer else null,
        .call_createEquirectLayer = if (implemented.call_createEquirectLayer) &call_createEquirectLayer else null,
        .call_createQuadLayer = if (implemented.call_createQuadLayer) &call_createQuadLayer else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("XRMediaBinding has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(XRMediaBindingImpl, "init") and @hasDecl(XRMediaBindingImpl, "initOwn")) @compileError("XRMediaBindingImpl defines both init and initOwn");
        if (comptime @hasDecl(XRMediaBindingImpl, "init")) return XRMediaBindingImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(XRMediaBindingImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try XRMediaBindingImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(XRMediaBindingImpl, "init")) return false;
        if (comptime @hasDecl(XRMediaBindingImpl, "construction_args")) {
            inline for (XRMediaBindingImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(XRMediaBindingImpl, "deinit") and @hasDecl(XRMediaBindingImpl, "deinitOwn")) @compileError("XRMediaBindingImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(XRMediaBindingImpl, "deinit")) return XRMediaBindingImpl.deinit(instance);
        if (comptime @hasDecl(XRMediaBindingImpl, "deinitOwn")) XRMediaBindingImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "XRMediaBinding")) {
            if (comptime @hasDecl(impls.XRMediaBinding, "installHooks")) impls.XRMediaBinding.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 1;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context, session: *runtime.Instance) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("XRMediaBindingImpl declares no call_constructor: XRMediaBinding's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(XRMediaBindingImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try XRMediaBindingImpl.call_constructor(instance, session);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try XRMediaBindingImpl.call_constructor(ctx, session);
        }
    }

    /// WebIDL interface types: the interface each interface-typed constructor
    /// argument converts to (ConstructorArgs variant - "" for a sole
    /// constructor -, argument index, interface).
    pub const constructor_interface_arguments = .{
        .{ "", 0, "XRSession" },
    };

    pub fn call_createQuadLayer(instance: *runtime.Instance, video: *runtime.Instance, init_data: webidl.Opt(XRMediaQuadLayerInit)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_createQuadLayer) @compileError("XRMediaBindingImpl declares no call_createQuadLayer: XRMediaBinding.createQuadLayer is not implemented");

        return try XRMediaBindingImpl.call_createQuadLayer(instance, video, init_data);
    }

    pub fn call_createCylinderLayer(instance: *runtime.Instance, video: *runtime.Instance, init_data: webidl.Opt(XRMediaCylinderLayerInit)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_createCylinderLayer) @compileError("XRMediaBindingImpl declares no call_createCylinderLayer: XRMediaBinding.createCylinderLayer is not implemented");

        return try XRMediaBindingImpl.call_createCylinderLayer(instance, video, init_data);
    }

    pub fn call_createEquirectLayer(instance: *runtime.Instance, video: *runtime.Instance, init_data: webidl.Opt(XRMediaEquirectLayerInit)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_createEquirectLayer) @compileError("XRMediaBindingImpl declares no call_createEquirectLayer: XRMediaBinding.createEquirectLayer is not implemented");

        return try XRMediaBindingImpl.call_createEquirectLayer(instance, video, init_data);
    }

    /// WebIDL interface types: the interface each interface-typed argument
    /// and attribute value converts to - a TypeError unless the value implements
    /// it (function, argument index - an attribute setter's value is 0 -,
    /// interface; a nullable, sequence or record value by its elements').
    pub const interface_arguments = .{
        .{ "call_createQuadLayer", 0, "HTMLVideoElement" },
        .{ "call_createCylinderLayer", 0, "HTMLVideoElement" },
        .{ "call_createEquirectLayer", 0, "HTMLVideoElement" },
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .call_createQuadLayer = false, // XRMediaBindingImpl.call_createQuadLayer is a NotImplemented stub
        .call_createCylinderLayer = false, // XRMediaBindingImpl.call_createCylinderLayer is a NotImplemented stub
        .call_createEquirectLayer = false, // XRMediaBindingImpl.call_createEquirectLayer is a NotImplemented stub
        .call_constructor = @hasDecl(XRMediaBindingImpl, "call_constructor"),
    };
};
