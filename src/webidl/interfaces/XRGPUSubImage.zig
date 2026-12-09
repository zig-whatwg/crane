//! Generated from: webxr-webgpu-binding.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const XRGPUSubImageImpl = @import("impls").XRGPUSubImage;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const XRSubImage = @import("interfaces").XRSubImage;
const XRViewport = @import("interfaces").XRViewport;
const GPUTextureViewDescriptor = @import("dictionaries").GPUTextureViewDescriptor;
const GPUTexture = @import("interfaces").GPUTexture;

pub const XRGPUSubImage = struct {
    pub const Meta = struct {
        pub const name = "XRGPUSubImage";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = XRSubImage.State;
        pub const ParentInterface = XRSubImage;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier_list = &.{"Window"} } },
            .{ .name = "SecureContext" },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{
            .Window = true,
        };

        /// Globals with no interface object for this interface (golden rule 2:
        /// src/webidl/codegen/interface_object_removals.zig); "*" is every global.
        pub const no_interface_object_in = .{"*"};

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("XRGPUSubImage", implemented, .{
            .{ "colorTexture", "get_colorTexture", null },
            .{ "depthStencilTexture", "get_depthStencilTexture", null },
            .{ "motionVectorTexture", "get_motionVectorTexture", null },
        });

        /// [SameObject] attributes whose child the owner keeps (in its State, its rare
        /// data or its impl): the binding ties the child's wrapper to the owner's.
        pub const same_object_attributes = .{
            "colorTexture",
            "depthStencilTexture",
            "motionVectorTexture",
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
        pub const eager_properties = webidl.exposure.attributes("XRGPUSubImage", implemented, .{
            .{ "colorTexture", "get_colorTexture", null },
            .{ "depthStencilTexture", "get_depthStencilTexture", null },
            .{ "motionVectorTexture", "get_motionVectorTexture", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("XRGPUSubImage", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            cached_colorTexture: ?*runtime.Instance = null,
            cached_depthStencilTexture: ?*runtime.Instance = null,
            cached_motionVectorTexture: ?*runtime.Instance = null,
            _internal: ?*XRGPUSubImageImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_colorTexture = if (implemented.get_colorTexture) &get_colorTexture else null,
        .get_depthStencilTexture = if (implemented.get_depthStencilTexture) &get_depthStencilTexture else null,
        .get_motionVectorTexture = if (implemented.get_motionVectorTexture) &get_motionVectorTexture else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("XRGPUSubImage has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(XRGPUSubImageImpl, "init") and @hasDecl(XRGPUSubImageImpl, "initOwn")) @compileError("XRGPUSubImageImpl defines both init and initOwn");
        if (comptime @hasDecl(XRGPUSubImageImpl, "init")) return XRGPUSubImageImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(XRGPUSubImageImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try XRGPUSubImageImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(XRGPUSubImageImpl, "init")) return false;
        if (comptime @hasDecl(XRGPUSubImageImpl, "construction_args")) {
            inline for (XRGPUSubImageImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(XRGPUSubImageImpl, "deinit") and @hasDecl(XRGPUSubImageImpl, "deinitOwn")) @compileError("XRGPUSubImageImpl defines both deinit and deinitOwn");
        @import("dom").same_object_cache.end(State, instance);
        if (comptime @hasDecl(XRGPUSubImageImpl, "deinit")) return XRGPUSubImageImpl.deinit(instance);
        if (comptime @hasDecl(XRGPUSubImageImpl, "deinitOwn")) XRGPUSubImageImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "XRGPUSubImage")) {
            if (comptime @hasDecl(impls.XRGPUSubImage, "installHooks")) impls.XRGPUSubImage.installHooks();
        }
    }

    /// Extended attributes: [SameObject]
    pub fn get_colorTexture(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_colorTexture) @compileError("XRGPUSubImageImpl declares no get_colorTexture: XRGPUSubImage.colorTexture is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_colorTexture) |cached| {
            return cached;
        }
        const value = try XRGPUSubImageImpl.get_colorTexture(instance);
        try @import("dom").same_object_cache.made(instance, value, "colorTexture", .impl_keeps);
        state.own.cached_colorTexture = value;
        return value;
    }

    /// Extended attributes: [SameObject]
    pub fn get_depthStencilTexture(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_depthStencilTexture) @compileError("XRGPUSubImageImpl declares no get_depthStencilTexture: XRGPUSubImage.depthStencilTexture is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_depthStencilTexture) |cached| {
            return cached;
        }
        const value = try XRGPUSubImageImpl.get_depthStencilTexture(instance);
        if (value) |child| try @import("dom").same_object_cache.made(instance, child, "depthStencilTexture", .impl_keeps);
        state.own.cached_depthStencilTexture = value;
        return value;
    }

    /// Extended attributes: [SameObject]
    pub fn get_motionVectorTexture(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_motionVectorTexture) @compileError("XRGPUSubImageImpl declares no get_motionVectorTexture: XRGPUSubImage.motionVectorTexture is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_motionVectorTexture) |cached| {
            return cached;
        }
        const value = try XRGPUSubImageImpl.get_motionVectorTexture(instance);
        if (value) |child| try @import("dom").same_object_cache.made(instance, child, "motionVectorTexture", .impl_keeps);
        state.own.cached_motionVectorTexture = value;
        return value;
    }

    pub fn call_getViewDescriptor(instance: *runtime.Instance) anyerror!GPUTextureViewDescriptor {
        if (comptime !implemented.call_getViewDescriptor) @compileError("XRGPUSubImageImpl declares no call_getViewDescriptor: XRGPUSubImage.getViewDescriptor is not implemented");
        return try XRGPUSubImageImpl.call_getViewDescriptor(instance);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_colorTexture = false, // XRGPUSubImageImpl.get_colorTexture is a NotImplemented stub
        .get_depthStencilTexture = @hasDecl(XRGPUSubImageImpl, "get_depthStencilTexture"),
        .get_motionVectorTexture = @hasDecl(XRGPUSubImageImpl, "get_motionVectorTexture"),
        .call_getViewDescriptor = false, // XRGPUSubImageImpl.call_getViewDescriptor is a NotImplemented stub
    };
};
