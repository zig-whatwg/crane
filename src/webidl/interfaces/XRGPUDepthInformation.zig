//! Generated from: webxr-depth-sensing.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const XRGPUDepthInformationImpl = @import("impls").XRGPUDepthInformation;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const XRDepthInformation = @import("interfaces").XRDepthInformation;
const XRRigidTransform = @import("interfaces").XRRigidTransform;
const GPUTextureViewDescriptor = @import("dictionaries").GPUTextureViewDescriptor;
const GPUTexture = @import("interfaces").GPUTexture;

pub const XRGPUDepthInformation = struct {
    pub const Meta = struct {
        pub const name = "XRGPUDepthInformation";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = XRDepthInformation.State;
        pub const ParentInterface = XRDepthInformation;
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
        pub const properties = webidl.exposure.attributes("XRGPUDepthInformation", implemented, .{
            .{ "texture", "get_texture", null },
        });

        /// [SameObject] attributes whose child the owner keeps (in its State, its rare
        /// data or its impl): the binding ties the child's wrapper to the owner's.
        pub const same_object_attributes = .{
            "texture",
        };

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "getViewDescriptor", "call_getViewDescriptor", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "getViewDescriptor",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("XRGPUDepthInformation", implemented, .{
            .{ "texture", "get_texture", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("XRGPUDepthInformation", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            cached_texture: ?*runtime.Instance = null,
            _internal: ?*XRGPUDepthInformationImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_texture = if (implemented.get_texture) &get_texture else null,

        .call_getViewDescriptor = if (implemented.call_getViewDescriptor) &call_getViewDescriptor else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("XRGPUDepthInformation has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(XRGPUDepthInformationImpl, "init") and @hasDecl(XRGPUDepthInformationImpl, "initOwn")) @compileError("XRGPUDepthInformationImpl defines both init and initOwn");
        if (comptime @hasDecl(XRGPUDepthInformationImpl, "init")) return XRGPUDepthInformationImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(XRGPUDepthInformationImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try XRGPUDepthInformationImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(XRGPUDepthInformationImpl, "init")) return false;
        if (comptime @hasDecl(XRGPUDepthInformationImpl, "construction_args")) {
            inline for (XRGPUDepthInformationImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(XRGPUDepthInformationImpl, "deinit") and @hasDecl(XRGPUDepthInformationImpl, "deinitOwn")) @compileError("XRGPUDepthInformationImpl defines both deinit and deinitOwn");
        @import("dom").same_object_cache.end(State, instance);
        if (comptime @hasDecl(XRGPUDepthInformationImpl, "deinit")) return XRGPUDepthInformationImpl.deinit(instance);
        if (comptime @hasDecl(XRGPUDepthInformationImpl, "deinitOwn")) XRGPUDepthInformationImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "XRGPUDepthInformation")) {
            if (comptime @hasDecl(impls.XRGPUDepthInformation, "installHooks")) impls.XRGPUDepthInformation.installHooks();
        }
    }

    /// Extended attributes: [SameObject]
    pub fn get_texture(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_texture) @compileError("XRGPUDepthInformationImpl declares no get_texture: XRGPUDepthInformation.texture is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_texture) |cached| {
            return cached;
        }
        const value = try XRGPUDepthInformationImpl.get_texture(instance);
        try @import("dom").same_object_cache.made(instance, value, "texture", .impl_keeps);
        state.own.cached_texture = value;
        return value;
    }

    pub fn call_getViewDescriptor(instance: *runtime.Instance) anyerror!GPUTextureViewDescriptor {
        if (comptime !implemented.call_getViewDescriptor) @compileError("XRGPUDepthInformationImpl declares no call_getViewDescriptor: XRGPUDepthInformation.getViewDescriptor is not implemented");
        return try XRGPUDepthInformationImpl.call_getViewDescriptor(instance);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_texture = false, // XRGPUDepthInformationImpl.get_texture is a NotImplemented stub
        .call_getViewDescriptor = false, // XRGPUDepthInformationImpl.call_getViewDescriptor is a NotImplemented stub
    };
};
