//! Generated from: WEBGL_compressed_texture_s3tc_srgb.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const WEBGL_compressed_texture_s3tc_srgbImpl = @import("impls").WEBGL_compressed_texture_s3tc_srgb;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const GLenum = @import("typedefs").GLenum;

pub const WEBGL_compressed_texture_s3tc_srgb = struct {
    pub const Meta = struct {
        pub const name = "WEBGL_compressed_texture_s3tc_srgb";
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
        pub const properties = webidl.exposure.attributes("WEBGL_compressed_texture_s3tc_srgb", implemented, .{});

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Constants binding hints for V8Interface (JS name, getter fn name)
        pub const constants = .{
            .{ "COMPRESSED_SRGB_S3TC_DXT1_EXT", "get_COMPRESSED_SRGB_S3TC_DXT1_EXT" },
            .{ "COMPRESSED_SRGB_ALPHA_S3TC_DXT1_EXT", "get_COMPRESSED_SRGB_ALPHA_S3TC_DXT1_EXT" },
            .{ "COMPRESSED_SRGB_ALPHA_S3TC_DXT3_EXT", "get_COMPRESSED_SRGB_ALPHA_S3TC_DXT3_EXT" },
            .{ "COMPRESSED_SRGB_ALPHA_S3TC_DXT5_EXT", "get_COMPRESSED_SRGB_ALPHA_S3TC_DXT5_EXT" },
        };

        /// Methods defined/overridden by this interface
        pub const own_methods = .{};

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("WEBGL_compressed_texture_s3tc_srgb", implemented, .{});

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("WEBGL_compressed_texture_s3tc_srgb", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*WEBGL_compressed_texture_s3tc_srgbImpl.InternalState = null,
        },
    );

    // ========================================
    // Constants (static getters)
    // ========================================

    /// WebIDL constant: const GLenum COMPRESSED_SRGB_S3TC_DXT1_EXT = 35916;
    pub fn get_COMPRESSED_SRGB_S3TC_DXT1_EXT() GLenum {
        return 35916;
    }

    /// WebIDL constant: const GLenum COMPRESSED_SRGB_ALPHA_S3TC_DXT1_EXT = 35917;
    pub fn get_COMPRESSED_SRGB_ALPHA_S3TC_DXT1_EXT() GLenum {
        return 35917;
    }

    /// WebIDL constant: const GLenum COMPRESSED_SRGB_ALPHA_S3TC_DXT3_EXT = 35918;
    pub fn get_COMPRESSED_SRGB_ALPHA_S3TC_DXT3_EXT() GLenum {
        return 35918;
    }

    /// WebIDL constant: const GLenum COMPRESSED_SRGB_ALPHA_S3TC_DXT5_EXT = 35919;
    pub fn get_COMPRESSED_SRGB_ALPHA_S3TC_DXT5_EXT() GLenum {
        return 35919;
    }

    const delegates = .{
        .get_COMPRESSED_SRGB_ALPHA_S3TC_DXT1_EXT = &get_COMPRESSED_SRGB_ALPHA_S3TC_DXT1_EXT,
        .get_COMPRESSED_SRGB_ALPHA_S3TC_DXT3_EXT = &get_COMPRESSED_SRGB_ALPHA_S3TC_DXT3_EXT,
        .get_COMPRESSED_SRGB_ALPHA_S3TC_DXT5_EXT = &get_COMPRESSED_SRGB_ALPHA_S3TC_DXT5_EXT,
        .get_COMPRESSED_SRGB_S3TC_DXT1_EXT = &get_COMPRESSED_SRGB_S3TC_DXT1_EXT,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("WEBGL_compressed_texture_s3tc_srgb has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(WEBGL_compressed_texture_s3tc_srgbImpl, "init") and @hasDecl(WEBGL_compressed_texture_s3tc_srgbImpl, "initOwn")) @compileError("WEBGL_compressed_texture_s3tc_srgbImpl defines both init and initOwn");
        if (comptime @hasDecl(WEBGL_compressed_texture_s3tc_srgbImpl, "init")) return WEBGL_compressed_texture_s3tc_srgbImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(WEBGL_compressed_texture_s3tc_srgbImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try WEBGL_compressed_texture_s3tc_srgbImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(WEBGL_compressed_texture_s3tc_srgbImpl, "init")) return false;
        if (comptime @hasDecl(WEBGL_compressed_texture_s3tc_srgbImpl, "construction_args")) {
            inline for (WEBGL_compressed_texture_s3tc_srgbImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(WEBGL_compressed_texture_s3tc_srgbImpl, "deinit") and @hasDecl(WEBGL_compressed_texture_s3tc_srgbImpl, "deinitOwn")) @compileError("WEBGL_compressed_texture_s3tc_srgbImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(WEBGL_compressed_texture_s3tc_srgbImpl, "deinit")) return WEBGL_compressed_texture_s3tc_srgbImpl.deinit(instance);
        if (comptime @hasDecl(WEBGL_compressed_texture_s3tc_srgbImpl, "deinitOwn")) WEBGL_compressed_texture_s3tc_srgbImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "WEBGL_compressed_texture_s3tc_srgb")) {
            if (comptime @hasDecl(impls.WEBGL_compressed_texture_s3tc_srgb, "installHooks")) impls.WEBGL_compressed_texture_s3tc_srgb.installHooks();
        }
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{};
};
