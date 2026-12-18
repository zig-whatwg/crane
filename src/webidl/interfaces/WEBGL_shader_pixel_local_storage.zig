//! Generated from: WEBGL_shader_pixel_local_storage.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const WEBGL_shader_pixel_local_storageImpl = @import("impls").WEBGL_shader_pixel_local_storage;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const GLenum = @import("typedefs").GLenum;
const Int32List = @import("typedefs").Int32List;
const GLboolean = @import("typedefs").GLboolean;
const GLint = @import("typedefs").GLint;
const GLbitfield = @import("typedefs").GLbitfield;
const Float32List = @import("typedefs").Float32List;
const Uint32List = @import("typedefs").Uint32List;
const WebGLTexture = @import("interfaces").WebGLTexture;

pub const WEBGL_shader_pixel_local_storage = struct {
    pub const Meta = struct {
        pub const name = "WEBGL_shader_pixel_local_storage";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier_list = &.{ "Window", "Worker" } } },
            .{ .name = "LegacyNoInterfaceObject" },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{
            .Window = true,
            .Worker = true,
        };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("WEBGL_shader_pixel_local_storage", implemented, .{});

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "isCoherent", "call_isCoherent", 0 },
            .{ "framebufferTexturePixelLocalStorageWEBGL", "call_framebufferTexturePixelLocalStorageWEBGL", 5 },
            .{ "framebufferPixelLocalClearValuefvWEBGL", "call_framebufferPixelLocalClearValuefvWEBGL", 2 },
            .{ "framebufferPixelLocalClearValueivWEBGL", "call_framebufferPixelLocalClearValueivWEBGL", 2 },
            .{ "framebufferPixelLocalClearValueuivWEBGL", "call_framebufferPixelLocalClearValueuivWEBGL", 2 },
            .{ "beginPixelLocalStorageWEBGL", "call_beginPixelLocalStorageWEBGL", 1 },
            .{ "endPixelLocalStorageWEBGL", "call_endPixelLocalStorageWEBGL", 1 },
            .{ "pixelLocalStorageBarrierWEBGL", "call_pixelLocalStorageBarrierWEBGL", 0 },
            .{ "getFramebufferPixelLocalStorageParameterWEBGL", "call_getFramebufferPixelLocalStorageParameterWEBGL", 2 },
        });

        /// Constants binding hints for V8Interface (JS name, getter fn name)
        pub const constants = .{
            .{ "MAX_PIXEL_LOCAL_STORAGE_PLANES_WEBGL", "get_MAX_PIXEL_LOCAL_STORAGE_PLANES_WEBGL" },
            .{ "MAX_COMBINED_DRAW_BUFFERS_AND_PIXEL_LOCAL_STORAGE_PLANES_WEBGL", "get_MAX_COMBINED_DRAW_BUFFERS_AND_PIXEL_LOCAL_STORAGE_PLANES_WEBGL" },
            .{ "PIXEL_LOCAL_STORAGE_ACTIVE_PLANES_WEBGL", "get_PIXEL_LOCAL_STORAGE_ACTIVE_PLANES_WEBGL" },
            .{ "LOAD_OP_ZERO_WEBGL", "get_LOAD_OP_ZERO_WEBGL" },
            .{ "LOAD_OP_CLEAR_WEBGL", "get_LOAD_OP_CLEAR_WEBGL" },
            .{ "LOAD_OP_LOAD_WEBGL", "get_LOAD_OP_LOAD_WEBGL" },
            .{ "STORE_OP_STORE_WEBGL", "get_STORE_OP_STORE_WEBGL" },
            .{ "PIXEL_LOCAL_INTERNAL_FORMAT_WEBGL", "get_PIXEL_LOCAL_INTERNAL_FORMAT_WEBGL" },
            .{ "PIXEL_LOCAL_TEXTURE_NAME_WEBGL", "get_PIXEL_LOCAL_TEXTURE_NAME_WEBGL" },
            .{ "PIXEL_LOCAL_TEXTURE_LEVEL_WEBGL", "get_PIXEL_LOCAL_TEXTURE_LEVEL_WEBGL" },
            .{ "PIXEL_LOCAL_TEXTURE_LAYER_WEBGL", "get_PIXEL_LOCAL_TEXTURE_LAYER_WEBGL" },
            .{ "PIXEL_LOCAL_USAGE_WEBGL", "get_PIXEL_LOCAL_USAGE_WEBGL" },
            .{ "PIXEL_LOCAL_CLEAR_VALUE_FLOAT_WEBGL", "get_PIXEL_LOCAL_CLEAR_VALUE_FLOAT_WEBGL" },
            .{ "PIXEL_LOCAL_CLEAR_VALUE_INT_WEBGL", "get_PIXEL_LOCAL_CLEAR_VALUE_INT_WEBGL" },
            .{ "PIXEL_LOCAL_CLEAR_VALUE_UNSIGNED_INT_WEBGL", "get_PIXEL_LOCAL_CLEAR_VALUE_UNSIGNED_INT_WEBGL" },
            .{ "PIXEL_LOCAL_USAGE_ALWAYS_NONCOHERENT_BIT_WEBGL", "get_PIXEL_LOCAL_USAGE_ALWAYS_NONCOHERENT_BIT_WEBGL" },
        };

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "isCoherent",
            "framebufferTexturePixelLocalStorageWEBGL",
            "framebufferPixelLocalClearValuefvWEBGL",
            "framebufferPixelLocalClearValueivWEBGL",
            "framebufferPixelLocalClearValueuivWEBGL",
            "beginPixelLocalStorageWEBGL",
            "endPixelLocalStorageWEBGL",
            "pixelLocalStorageBarrierWEBGL",
            "getFramebufferPixelLocalStorageParameterWEBGL",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("WEBGL_shader_pixel_local_storage", implemented, .{});

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("WEBGL_shader_pixel_local_storage", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*WEBGL_shader_pixel_local_storageImpl.InternalState = null,
        },
    );

    // ========================================
    // Constants (static getters)
    // ========================================

    /// WebIDL constant: const GLenum MAX_PIXEL_LOCAL_STORAGE_PLANES_WEBGL = 38624;
    pub fn get_MAX_PIXEL_LOCAL_STORAGE_PLANES_WEBGL() GLenum {
        return 38624;
    }

    /// WebIDL constant: const GLenum MAX_COMBINED_DRAW_BUFFERS_AND_PIXEL_LOCAL_STORAGE_PLANES_WEBGL = 38625;
    pub fn get_MAX_COMBINED_DRAW_BUFFERS_AND_PIXEL_LOCAL_STORAGE_PLANES_WEBGL() GLenum {
        return 38625;
    }

    /// WebIDL constant: const GLenum PIXEL_LOCAL_STORAGE_ACTIVE_PLANES_WEBGL = 38626;
    pub fn get_PIXEL_LOCAL_STORAGE_ACTIVE_PLANES_WEBGL() GLenum {
        return 38626;
    }

    /// WebIDL constant: const GLenum LOAD_OP_ZERO_WEBGL = 38627;
    pub fn get_LOAD_OP_ZERO_WEBGL() GLenum {
        return 38627;
    }

    /// WebIDL constant: const GLenum LOAD_OP_CLEAR_WEBGL = 38628;
    pub fn get_LOAD_OP_CLEAR_WEBGL() GLenum {
        return 38628;
    }

    /// WebIDL constant: const GLenum LOAD_OP_LOAD_WEBGL = 38629;
    pub fn get_LOAD_OP_LOAD_WEBGL() GLenum {
        return 38629;
    }

    /// WebIDL constant: const GLenum STORE_OP_STORE_WEBGL = 38630;
    pub fn get_STORE_OP_STORE_WEBGL() GLenum {
        return 38630;
    }

    /// WebIDL constant: const GLenum PIXEL_LOCAL_INTERNAL_FORMAT_WEBGL = 38631;
    pub fn get_PIXEL_LOCAL_INTERNAL_FORMAT_WEBGL() GLenum {
        return 38631;
    }

    /// WebIDL constant: const GLenum PIXEL_LOCAL_TEXTURE_NAME_WEBGL = 38632;
    pub fn get_PIXEL_LOCAL_TEXTURE_NAME_WEBGL() GLenum {
        return 38632;
    }

    /// WebIDL constant: const GLenum PIXEL_LOCAL_TEXTURE_LEVEL_WEBGL = 38633;
    pub fn get_PIXEL_LOCAL_TEXTURE_LEVEL_WEBGL() GLenum {
        return 38633;
    }

    /// WebIDL constant: const GLenum PIXEL_LOCAL_TEXTURE_LAYER_WEBGL = 38634;
    pub fn get_PIXEL_LOCAL_TEXTURE_LAYER_WEBGL() GLenum {
        return 38634;
    }

    /// WebIDL constant: const GLenum PIXEL_LOCAL_USAGE_WEBGL = 38635;
    pub fn get_PIXEL_LOCAL_USAGE_WEBGL() GLenum {
        return 38635;
    }

    /// WebIDL constant: const GLenum PIXEL_LOCAL_CLEAR_VALUE_FLOAT_WEBGL = 38636;
    pub fn get_PIXEL_LOCAL_CLEAR_VALUE_FLOAT_WEBGL() GLenum {
        return 38636;
    }

    /// WebIDL constant: const GLenum PIXEL_LOCAL_CLEAR_VALUE_INT_WEBGL = 38637;
    pub fn get_PIXEL_LOCAL_CLEAR_VALUE_INT_WEBGL() GLenum {
        return 38637;
    }

    /// WebIDL constant: const GLenum PIXEL_LOCAL_CLEAR_VALUE_UNSIGNED_INT_WEBGL = 38638;
    pub fn get_PIXEL_LOCAL_CLEAR_VALUE_UNSIGNED_INT_WEBGL() GLenum {
        return 38638;
    }

    /// WebIDL constant: const GLenum PIXEL_LOCAL_USAGE_ALWAYS_NONCOHERENT_BIT_WEBGL = 1;
    pub fn get_PIXEL_LOCAL_USAGE_ALWAYS_NONCOHERENT_BIT_WEBGL() GLenum {
        return 1;
    }

    const delegates = .{
        .get_LOAD_OP_CLEAR_WEBGL = &get_LOAD_OP_CLEAR_WEBGL,
        .get_LOAD_OP_LOAD_WEBGL = &get_LOAD_OP_LOAD_WEBGL,
        .get_LOAD_OP_ZERO_WEBGL = &get_LOAD_OP_ZERO_WEBGL,
        .get_MAX_COMBINED_DRAW_BUFFERS_AND_PIXEL_LOCAL_STORAGE_PLANES_WEBGL = &get_MAX_COMBINED_DRAW_BUFFERS_AND_PIXEL_LOCAL_STORAGE_PLANES_WEBGL,
        .get_MAX_PIXEL_LOCAL_STORAGE_PLANES_WEBGL = &get_MAX_PIXEL_LOCAL_STORAGE_PLANES_WEBGL,
        .get_PIXEL_LOCAL_CLEAR_VALUE_FLOAT_WEBGL = &get_PIXEL_LOCAL_CLEAR_VALUE_FLOAT_WEBGL,
        .get_PIXEL_LOCAL_CLEAR_VALUE_INT_WEBGL = &get_PIXEL_LOCAL_CLEAR_VALUE_INT_WEBGL,
        .get_PIXEL_LOCAL_CLEAR_VALUE_UNSIGNED_INT_WEBGL = &get_PIXEL_LOCAL_CLEAR_VALUE_UNSIGNED_INT_WEBGL,
        .get_PIXEL_LOCAL_INTERNAL_FORMAT_WEBGL = &get_PIXEL_LOCAL_INTERNAL_FORMAT_WEBGL,
        .get_PIXEL_LOCAL_STORAGE_ACTIVE_PLANES_WEBGL = &get_PIXEL_LOCAL_STORAGE_ACTIVE_PLANES_WEBGL,
        .get_PIXEL_LOCAL_TEXTURE_LAYER_WEBGL = &get_PIXEL_LOCAL_TEXTURE_LAYER_WEBGL,
        .get_PIXEL_LOCAL_TEXTURE_LEVEL_WEBGL = &get_PIXEL_LOCAL_TEXTURE_LEVEL_WEBGL,
        .get_PIXEL_LOCAL_TEXTURE_NAME_WEBGL = &get_PIXEL_LOCAL_TEXTURE_NAME_WEBGL,
        .get_PIXEL_LOCAL_USAGE_ALWAYS_NONCOHERENT_BIT_WEBGL = &get_PIXEL_LOCAL_USAGE_ALWAYS_NONCOHERENT_BIT_WEBGL,
        .get_PIXEL_LOCAL_USAGE_WEBGL = &get_PIXEL_LOCAL_USAGE_WEBGL,
        .get_STORE_OP_STORE_WEBGL = &get_STORE_OP_STORE_WEBGL,

        .call_beginPixelLocalStorageWEBGL = if (implemented.call_beginPixelLocalStorageWEBGL) &call_beginPixelLocalStorageWEBGL else null,
        .call_endPixelLocalStorageWEBGL = if (implemented.call_endPixelLocalStorageWEBGL) &call_endPixelLocalStorageWEBGL else null,
        .call_framebufferPixelLocalClearValuefvWEBGL = if (implemented.call_framebufferPixelLocalClearValuefvWEBGL) &call_framebufferPixelLocalClearValuefvWEBGL else null,
        .call_framebufferPixelLocalClearValueivWEBGL = if (implemented.call_framebufferPixelLocalClearValueivWEBGL) &call_framebufferPixelLocalClearValueivWEBGL else null,
        .call_framebufferPixelLocalClearValueuivWEBGL = if (implemented.call_framebufferPixelLocalClearValueuivWEBGL) &call_framebufferPixelLocalClearValueuivWEBGL else null,
        .call_framebufferTexturePixelLocalStorageWEBGL = if (implemented.call_framebufferTexturePixelLocalStorageWEBGL) &call_framebufferTexturePixelLocalStorageWEBGL else null,
        .call_getFramebufferPixelLocalStorageParameterWEBGL = if (implemented.call_getFramebufferPixelLocalStorageParameterWEBGL) &call_getFramebufferPixelLocalStorageParameterWEBGL else null,
        .call_isCoherent = if (implemented.call_isCoherent) &call_isCoherent else null,
        .call_pixelLocalStorageBarrierWEBGL = if (implemented.call_pixelLocalStorageBarrierWEBGL) &call_pixelLocalStorageBarrierWEBGL else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("WEBGL_shader_pixel_local_storage has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(WEBGL_shader_pixel_local_storageImpl, "init") and @hasDecl(WEBGL_shader_pixel_local_storageImpl, "initOwn")) @compileError("WEBGL_shader_pixel_local_storageImpl defines both init and initOwn");
        if (comptime @hasDecl(WEBGL_shader_pixel_local_storageImpl, "init")) return WEBGL_shader_pixel_local_storageImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(WEBGL_shader_pixel_local_storageImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try WEBGL_shader_pixel_local_storageImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(WEBGL_shader_pixel_local_storageImpl, "init")) return false;
        if (comptime @hasDecl(WEBGL_shader_pixel_local_storageImpl, "construction_args")) {
            inline for (WEBGL_shader_pixel_local_storageImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(WEBGL_shader_pixel_local_storageImpl, "deinit") and @hasDecl(WEBGL_shader_pixel_local_storageImpl, "deinitOwn")) @compileError("WEBGL_shader_pixel_local_storageImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(WEBGL_shader_pixel_local_storageImpl, "deinit")) return WEBGL_shader_pixel_local_storageImpl.deinit(instance);
        if (comptime @hasDecl(WEBGL_shader_pixel_local_storageImpl, "deinitOwn")) WEBGL_shader_pixel_local_storageImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "WEBGL_shader_pixel_local_storage")) {
            if (comptime @hasDecl(impls.WEBGL_shader_pixel_local_storage, "installHooks")) impls.WEBGL_shader_pixel_local_storage.installHooks();
        }
    }

    pub fn call_framebufferTexturePixelLocalStorageWEBGL(instance: *runtime.Instance, plane: GLint, texture: ?*runtime.Instance, level: GLint, layer: GLint, usage: GLbitfield) anyerror!void {
        if (comptime !implemented.call_framebufferTexturePixelLocalStorageWEBGL) @compileError("WEBGL_shader_pixel_local_storageImpl declares no call_framebufferTexturePixelLocalStorageWEBGL: WEBGL_shader_pixel_local_storage.framebufferTexturePixelLocalStorageWEBGL is not implemented");

        return try WEBGL_shader_pixel_local_storageImpl.call_framebufferTexturePixelLocalStorageWEBGL(instance, plane, texture, level, layer, usage);
    }

    pub fn call_endPixelLocalStorageWEBGL(instance: *runtime.Instance, storeops: []const GLenum) anyerror!void {
        if (comptime !implemented.call_endPixelLocalStorageWEBGL) @compileError("WEBGL_shader_pixel_local_storageImpl declares no call_endPixelLocalStorageWEBGL: WEBGL_shader_pixel_local_storage.endPixelLocalStorageWEBGL is not implemented");

        return try WEBGL_shader_pixel_local_storageImpl.call_endPixelLocalStorageWEBGL(instance, storeops);
    }

    pub fn call_isCoherent(instance: *runtime.Instance) anyerror!GLboolean {
        if (comptime !implemented.call_isCoherent) @compileError("WEBGL_shader_pixel_local_storageImpl declares no call_isCoherent: WEBGL_shader_pixel_local_storage.isCoherent is not implemented");
        return try WEBGL_shader_pixel_local_storageImpl.call_isCoherent(instance);
    }

    pub fn call_framebufferPixelLocalClearValueivWEBGL(instance: *runtime.Instance, plane: GLint, value: Int32List, srcOffset: webidl.Opt(u64)) anyerror!void {
        if (comptime !implemented.call_framebufferPixelLocalClearValueivWEBGL) @compileError("WEBGL_shader_pixel_local_storageImpl declares no call_framebufferPixelLocalClearValueivWEBGL: WEBGL_shader_pixel_local_storage.framebufferPixelLocalClearValueivWEBGL is not implemented");

        return try WEBGL_shader_pixel_local_storageImpl.call_framebufferPixelLocalClearValueivWEBGL(instance, plane, value, srcOffset);
    }

    pub fn call_getFramebufferPixelLocalStorageParameterWEBGL(instance: *runtime.Instance, plane: GLint, pname: GLenum) anyerror!runtime.JSValue {
        if (comptime !implemented.call_getFramebufferPixelLocalStorageParameterWEBGL) @compileError("WEBGL_shader_pixel_local_storageImpl declares no call_getFramebufferPixelLocalStorageParameterWEBGL: WEBGL_shader_pixel_local_storage.getFramebufferPixelLocalStorageParameterWEBGL is not implemented");

        return try WEBGL_shader_pixel_local_storageImpl.call_getFramebufferPixelLocalStorageParameterWEBGL(instance, plane, pname);
    }

    pub fn call_framebufferPixelLocalClearValuefvWEBGL(instance: *runtime.Instance, plane: GLint, value: Float32List, srcOffset: webidl.Opt(u64)) anyerror!void {
        if (comptime !implemented.call_framebufferPixelLocalClearValuefvWEBGL) @compileError("WEBGL_shader_pixel_local_storageImpl declares no call_framebufferPixelLocalClearValuefvWEBGL: WEBGL_shader_pixel_local_storage.framebufferPixelLocalClearValuefvWEBGL is not implemented");

        return try WEBGL_shader_pixel_local_storageImpl.call_framebufferPixelLocalClearValuefvWEBGL(instance, plane, value, srcOffset);
    }

    pub fn call_beginPixelLocalStorageWEBGL(instance: *runtime.Instance, loadops: []const GLenum) anyerror!void {
        if (comptime !implemented.call_beginPixelLocalStorageWEBGL) @compileError("WEBGL_shader_pixel_local_storageImpl declares no call_beginPixelLocalStorageWEBGL: WEBGL_shader_pixel_local_storage.beginPixelLocalStorageWEBGL is not implemented");

        return try WEBGL_shader_pixel_local_storageImpl.call_beginPixelLocalStorageWEBGL(instance, loadops);
    }

    pub fn call_framebufferPixelLocalClearValueuivWEBGL(instance: *runtime.Instance, plane: GLint, value: Uint32List, srcOffset: webidl.Opt(u64)) anyerror!void {
        if (comptime !implemented.call_framebufferPixelLocalClearValueuivWEBGL) @compileError("WEBGL_shader_pixel_local_storageImpl declares no call_framebufferPixelLocalClearValueuivWEBGL: WEBGL_shader_pixel_local_storage.framebufferPixelLocalClearValueuivWEBGL is not implemented");

        return try WEBGL_shader_pixel_local_storageImpl.call_framebufferPixelLocalClearValueuivWEBGL(instance, plane, value, srcOffset);
    }

    pub fn call_pixelLocalStorageBarrierWEBGL(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_pixelLocalStorageBarrierWEBGL) @compileError("WEBGL_shader_pixel_local_storageImpl declares no call_pixelLocalStorageBarrierWEBGL: WEBGL_shader_pixel_local_storage.pixelLocalStorageBarrierWEBGL is not implemented");
        return try WEBGL_shader_pixel_local_storageImpl.call_pixelLocalStorageBarrierWEBGL(instance);
    }

    /// WebIDL sequence arguments: the slice parameters that are one sequence
    /// argument, converted in their place, never a variadic (bit i = argument i).
    pub const sequence_arguments = .{
        .{ "call_endPixelLocalStorageWEBGL", 0b1 },
        .{ "call_beginPixelLocalStorageWEBGL", 0b1 },
    };

    /// WebIDL interface types: the interface each interface-typed argument
    /// and attribute value converts to - a TypeError unless the value implements
    /// it (function, argument index - an attribute setter's value is 0 -,
    /// interface; a nullable, sequence or record value by its elements').
    pub const interface_arguments = .{
        .{ "call_framebufferTexturePixelLocalStorageWEBGL", 1, "WebGLTexture" },
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .call_framebufferTexturePixelLocalStorageWEBGL = false, // WEBGL_shader_pixel_local_storageImpl.call_framebufferTexturePixelLocalStorageWEBGL is a NotImplemented stub
        .call_endPixelLocalStorageWEBGL = false, // WEBGL_shader_pixel_local_storageImpl.call_endPixelLocalStorageWEBGL is a NotImplemented stub
        .call_isCoherent = false, // WEBGL_shader_pixel_local_storageImpl.call_isCoherent is a NotImplemented stub
        .call_framebufferPixelLocalClearValueivWEBGL = false, // WEBGL_shader_pixel_local_storageImpl.call_framebufferPixelLocalClearValueivWEBGL is a NotImplemented stub
        .call_getFramebufferPixelLocalStorageParameterWEBGL = false, // WEBGL_shader_pixel_local_storageImpl.call_getFramebufferPixelLocalStorageParameterWEBGL is a NotImplemented stub
        .call_framebufferPixelLocalClearValuefvWEBGL = false, // WEBGL_shader_pixel_local_storageImpl.call_framebufferPixelLocalClearValuefvWEBGL is a NotImplemented stub
        .call_beginPixelLocalStorageWEBGL = false, // WEBGL_shader_pixel_local_storageImpl.call_beginPixelLocalStorageWEBGL is a NotImplemented stub
        .call_framebufferPixelLocalClearValueuivWEBGL = false, // WEBGL_shader_pixel_local_storageImpl.call_framebufferPixelLocalClearValueuivWEBGL is a NotImplemented stub
        .call_pixelLocalStorageBarrierWEBGL = false, // WEBGL_shader_pixel_local_storageImpl.call_pixelLocalStorageBarrierWEBGL is a NotImplemented stub
    };
};
