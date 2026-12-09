//! Generated from: WEBGL_compressed_texture_astc.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const WEBGL_compressed_texture_astcImpl = @import("impls").WEBGL_compressed_texture_astc;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const GLenum = @import("typedefs").GLenum;
const DOMString = @import("typedefs").DOMString;

pub const WEBGL_compressed_texture_astc = struct {
    pub const Meta = struct {
        pub const name = "WEBGL_compressed_texture_astc";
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
        pub const properties = webidl.exposure.attributes("WEBGL_compressed_texture_astc", implemented, .{});

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "getSupportedProfiles", "call_getSupportedProfiles", 0 },
        });

        /// Constants binding hints for V8Interface (JS name, getter fn name)
        pub const constants = .{
            .{ "COMPRESSED_RGBA_ASTC_4x4_KHR", "get_COMPRESSED_RGBA_ASTC_4x4_KHR" },
            .{ "COMPRESSED_RGBA_ASTC_5x4_KHR", "get_COMPRESSED_RGBA_ASTC_5x4_KHR" },
            .{ "COMPRESSED_RGBA_ASTC_5x5_KHR", "get_COMPRESSED_RGBA_ASTC_5x5_KHR" },
            .{ "COMPRESSED_RGBA_ASTC_6x5_KHR", "get_COMPRESSED_RGBA_ASTC_6x5_KHR" },
            .{ "COMPRESSED_RGBA_ASTC_6x6_KHR", "get_COMPRESSED_RGBA_ASTC_6x6_KHR" },
            .{ "COMPRESSED_RGBA_ASTC_8x5_KHR", "get_COMPRESSED_RGBA_ASTC_8x5_KHR" },
            .{ "COMPRESSED_RGBA_ASTC_8x6_KHR", "get_COMPRESSED_RGBA_ASTC_8x6_KHR" },
            .{ "COMPRESSED_RGBA_ASTC_8x8_KHR", "get_COMPRESSED_RGBA_ASTC_8x8_KHR" },
            .{ "COMPRESSED_RGBA_ASTC_10x5_KHR", "get_COMPRESSED_RGBA_ASTC_10x5_KHR" },
            .{ "COMPRESSED_RGBA_ASTC_10x6_KHR", "get_COMPRESSED_RGBA_ASTC_10x6_KHR" },
            .{ "COMPRESSED_RGBA_ASTC_10x8_KHR", "get_COMPRESSED_RGBA_ASTC_10x8_KHR" },
            .{ "COMPRESSED_RGBA_ASTC_10x10_KHR", "get_COMPRESSED_RGBA_ASTC_10x10_KHR" },
            .{ "COMPRESSED_RGBA_ASTC_12x10_KHR", "get_COMPRESSED_RGBA_ASTC_12x10_KHR" },
            .{ "COMPRESSED_RGBA_ASTC_12x12_KHR", "get_COMPRESSED_RGBA_ASTC_12x12_KHR" },
            .{ "COMPRESSED_SRGB8_ALPHA8_ASTC_4x4_KHR", "get_COMPRESSED_SRGB8_ALPHA8_ASTC_4x4_KHR" },
            .{ "COMPRESSED_SRGB8_ALPHA8_ASTC_5x4_KHR", "get_COMPRESSED_SRGB8_ALPHA8_ASTC_5x4_KHR" },
            .{ "COMPRESSED_SRGB8_ALPHA8_ASTC_5x5_KHR", "get_COMPRESSED_SRGB8_ALPHA8_ASTC_5x5_KHR" },
            .{ "COMPRESSED_SRGB8_ALPHA8_ASTC_6x5_KHR", "get_COMPRESSED_SRGB8_ALPHA8_ASTC_6x5_KHR" },
            .{ "COMPRESSED_SRGB8_ALPHA8_ASTC_6x6_KHR", "get_COMPRESSED_SRGB8_ALPHA8_ASTC_6x6_KHR" },
            .{ "COMPRESSED_SRGB8_ALPHA8_ASTC_8x5_KHR", "get_COMPRESSED_SRGB8_ALPHA8_ASTC_8x5_KHR" },
            .{ "COMPRESSED_SRGB8_ALPHA8_ASTC_8x6_KHR", "get_COMPRESSED_SRGB8_ALPHA8_ASTC_8x6_KHR" },
            .{ "COMPRESSED_SRGB8_ALPHA8_ASTC_8x8_KHR", "get_COMPRESSED_SRGB8_ALPHA8_ASTC_8x8_KHR" },
            .{ "COMPRESSED_SRGB8_ALPHA8_ASTC_10x5_KHR", "get_COMPRESSED_SRGB8_ALPHA8_ASTC_10x5_KHR" },
            .{ "COMPRESSED_SRGB8_ALPHA8_ASTC_10x6_KHR", "get_COMPRESSED_SRGB8_ALPHA8_ASTC_10x6_KHR" },
            .{ "COMPRESSED_SRGB8_ALPHA8_ASTC_10x8_KHR", "get_COMPRESSED_SRGB8_ALPHA8_ASTC_10x8_KHR" },
            .{ "COMPRESSED_SRGB8_ALPHA8_ASTC_10x10_KHR", "get_COMPRESSED_SRGB8_ALPHA8_ASTC_10x10_KHR" },
            .{ "COMPRESSED_SRGB8_ALPHA8_ASTC_12x10_KHR", "get_COMPRESSED_SRGB8_ALPHA8_ASTC_12x10_KHR" },
            .{ "COMPRESSED_SRGB8_ALPHA8_ASTC_12x12_KHR", "get_COMPRESSED_SRGB8_ALPHA8_ASTC_12x12_KHR" },
        };

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "getSupportedProfiles",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("WEBGL_compressed_texture_astc", implemented, .{});

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("WEBGL_compressed_texture_astc", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*WEBGL_compressed_texture_astcImpl.InternalState = null,
        },
    );

    // ========================================
    // Constants (static getters)
    // ========================================

    /// WebIDL constant: const GLenum COMPRESSED_RGBA_ASTC_4x4_KHR = 37808;
    pub fn get_COMPRESSED_RGBA_ASTC_4x4_KHR() GLenum {
        return 37808;
    }

    /// WebIDL constant: const GLenum COMPRESSED_RGBA_ASTC_5x4_KHR = 37809;
    pub fn get_COMPRESSED_RGBA_ASTC_5x4_KHR() GLenum {
        return 37809;
    }

    /// WebIDL constant: const GLenum COMPRESSED_RGBA_ASTC_5x5_KHR = 37810;
    pub fn get_COMPRESSED_RGBA_ASTC_5x5_KHR() GLenum {
        return 37810;
    }

    /// WebIDL constant: const GLenum COMPRESSED_RGBA_ASTC_6x5_KHR = 37811;
    pub fn get_COMPRESSED_RGBA_ASTC_6x5_KHR() GLenum {
        return 37811;
    }

    /// WebIDL constant: const GLenum COMPRESSED_RGBA_ASTC_6x6_KHR = 37812;
    pub fn get_COMPRESSED_RGBA_ASTC_6x6_KHR() GLenum {
        return 37812;
    }

    /// WebIDL constant: const GLenum COMPRESSED_RGBA_ASTC_8x5_KHR = 37813;
    pub fn get_COMPRESSED_RGBA_ASTC_8x5_KHR() GLenum {
        return 37813;
    }

    /// WebIDL constant: const GLenum COMPRESSED_RGBA_ASTC_8x6_KHR = 37814;
    pub fn get_COMPRESSED_RGBA_ASTC_8x6_KHR() GLenum {
        return 37814;
    }

    /// WebIDL constant: const GLenum COMPRESSED_RGBA_ASTC_8x8_KHR = 37815;
    pub fn get_COMPRESSED_RGBA_ASTC_8x8_KHR() GLenum {
        return 37815;
    }

    /// WebIDL constant: const GLenum COMPRESSED_RGBA_ASTC_10x5_KHR = 37816;
    pub fn get_COMPRESSED_RGBA_ASTC_10x5_KHR() GLenum {
        return 37816;
    }

    /// WebIDL constant: const GLenum COMPRESSED_RGBA_ASTC_10x6_KHR = 37817;
    pub fn get_COMPRESSED_RGBA_ASTC_10x6_KHR() GLenum {
        return 37817;
    }

    /// WebIDL constant: const GLenum COMPRESSED_RGBA_ASTC_10x8_KHR = 37818;
    pub fn get_COMPRESSED_RGBA_ASTC_10x8_KHR() GLenum {
        return 37818;
    }

    /// WebIDL constant: const GLenum COMPRESSED_RGBA_ASTC_10x10_KHR = 37819;
    pub fn get_COMPRESSED_RGBA_ASTC_10x10_KHR() GLenum {
        return 37819;
    }

    /// WebIDL constant: const GLenum COMPRESSED_RGBA_ASTC_12x10_KHR = 37820;
    pub fn get_COMPRESSED_RGBA_ASTC_12x10_KHR() GLenum {
        return 37820;
    }

    /// WebIDL constant: const GLenum COMPRESSED_RGBA_ASTC_12x12_KHR = 37821;
    pub fn get_COMPRESSED_RGBA_ASTC_12x12_KHR() GLenum {
        return 37821;
    }

    /// WebIDL constant: const GLenum COMPRESSED_SRGB8_ALPHA8_ASTC_4x4_KHR = 37840;
    pub fn get_COMPRESSED_SRGB8_ALPHA8_ASTC_4x4_KHR() GLenum {
        return 37840;
    }

    /// WebIDL constant: const GLenum COMPRESSED_SRGB8_ALPHA8_ASTC_5x4_KHR = 37841;
    pub fn get_COMPRESSED_SRGB8_ALPHA8_ASTC_5x4_KHR() GLenum {
        return 37841;
    }

    /// WebIDL constant: const GLenum COMPRESSED_SRGB8_ALPHA8_ASTC_5x5_KHR = 37842;
    pub fn get_COMPRESSED_SRGB8_ALPHA8_ASTC_5x5_KHR() GLenum {
        return 37842;
    }

    /// WebIDL constant: const GLenum COMPRESSED_SRGB8_ALPHA8_ASTC_6x5_KHR = 37843;
    pub fn get_COMPRESSED_SRGB8_ALPHA8_ASTC_6x5_KHR() GLenum {
        return 37843;
    }

    /// WebIDL constant: const GLenum COMPRESSED_SRGB8_ALPHA8_ASTC_6x6_KHR = 37844;
    pub fn get_COMPRESSED_SRGB8_ALPHA8_ASTC_6x6_KHR() GLenum {
        return 37844;
    }

    /// WebIDL constant: const GLenum COMPRESSED_SRGB8_ALPHA8_ASTC_8x5_KHR = 37845;
    pub fn get_COMPRESSED_SRGB8_ALPHA8_ASTC_8x5_KHR() GLenum {
        return 37845;
    }

    /// WebIDL constant: const GLenum COMPRESSED_SRGB8_ALPHA8_ASTC_8x6_KHR = 37846;
    pub fn get_COMPRESSED_SRGB8_ALPHA8_ASTC_8x6_KHR() GLenum {
        return 37846;
    }

    /// WebIDL constant: const GLenum COMPRESSED_SRGB8_ALPHA8_ASTC_8x8_KHR = 37847;
    pub fn get_COMPRESSED_SRGB8_ALPHA8_ASTC_8x8_KHR() GLenum {
        return 37847;
    }

    /// WebIDL constant: const GLenum COMPRESSED_SRGB8_ALPHA8_ASTC_10x5_KHR = 37848;
    pub fn get_COMPRESSED_SRGB8_ALPHA8_ASTC_10x5_KHR() GLenum {
        return 37848;
    }

    /// WebIDL constant: const GLenum COMPRESSED_SRGB8_ALPHA8_ASTC_10x6_KHR = 37849;
    pub fn get_COMPRESSED_SRGB8_ALPHA8_ASTC_10x6_KHR() GLenum {
        return 37849;
    }

    /// WebIDL constant: const GLenum COMPRESSED_SRGB8_ALPHA8_ASTC_10x8_KHR = 37850;
    pub fn get_COMPRESSED_SRGB8_ALPHA8_ASTC_10x8_KHR() GLenum {
        return 37850;
    }

    /// WebIDL constant: const GLenum COMPRESSED_SRGB8_ALPHA8_ASTC_10x10_KHR = 37851;
    pub fn get_COMPRESSED_SRGB8_ALPHA8_ASTC_10x10_KHR() GLenum {
        return 37851;
    }

    /// WebIDL constant: const GLenum COMPRESSED_SRGB8_ALPHA8_ASTC_12x10_KHR = 37852;
    pub fn get_COMPRESSED_SRGB8_ALPHA8_ASTC_12x10_KHR() GLenum {
        return 37852;
    }

    /// WebIDL constant: const GLenum COMPRESSED_SRGB8_ALPHA8_ASTC_12x12_KHR = 37853;
    pub fn get_COMPRESSED_SRGB8_ALPHA8_ASTC_12x12_KHR() GLenum {
        return 37853;
    }

    const delegates = .{
        .get_COMPRESSED_RGBA_ASTC_10x10_KHR = &get_COMPRESSED_RGBA_ASTC_10x10_KHR,
        .get_COMPRESSED_RGBA_ASTC_10x5_KHR = &get_COMPRESSED_RGBA_ASTC_10x5_KHR,
        .get_COMPRESSED_RGBA_ASTC_10x6_KHR = &get_COMPRESSED_RGBA_ASTC_10x6_KHR,
        .get_COMPRESSED_RGBA_ASTC_10x8_KHR = &get_COMPRESSED_RGBA_ASTC_10x8_KHR,
        .get_COMPRESSED_RGBA_ASTC_12x10_KHR = &get_COMPRESSED_RGBA_ASTC_12x10_KHR,
        .get_COMPRESSED_RGBA_ASTC_12x12_KHR = &get_COMPRESSED_RGBA_ASTC_12x12_KHR,
        .get_COMPRESSED_RGBA_ASTC_4x4_KHR = &get_COMPRESSED_RGBA_ASTC_4x4_KHR,
        .get_COMPRESSED_RGBA_ASTC_5x4_KHR = &get_COMPRESSED_RGBA_ASTC_5x4_KHR,
        .get_COMPRESSED_RGBA_ASTC_5x5_KHR = &get_COMPRESSED_RGBA_ASTC_5x5_KHR,
        .get_COMPRESSED_RGBA_ASTC_6x5_KHR = &get_COMPRESSED_RGBA_ASTC_6x5_KHR,
        .get_COMPRESSED_RGBA_ASTC_6x6_KHR = &get_COMPRESSED_RGBA_ASTC_6x6_KHR,
        .get_COMPRESSED_RGBA_ASTC_8x5_KHR = &get_COMPRESSED_RGBA_ASTC_8x5_KHR,
        .get_COMPRESSED_RGBA_ASTC_8x6_KHR = &get_COMPRESSED_RGBA_ASTC_8x6_KHR,
        .get_COMPRESSED_RGBA_ASTC_8x8_KHR = &get_COMPRESSED_RGBA_ASTC_8x8_KHR,
        .get_COMPRESSED_SRGB8_ALPHA8_ASTC_10x10_KHR = &get_COMPRESSED_SRGB8_ALPHA8_ASTC_10x10_KHR,
        .get_COMPRESSED_SRGB8_ALPHA8_ASTC_10x5_KHR = &get_COMPRESSED_SRGB8_ALPHA8_ASTC_10x5_KHR,
        .get_COMPRESSED_SRGB8_ALPHA8_ASTC_10x6_KHR = &get_COMPRESSED_SRGB8_ALPHA8_ASTC_10x6_KHR,
        .get_COMPRESSED_SRGB8_ALPHA8_ASTC_10x8_KHR = &get_COMPRESSED_SRGB8_ALPHA8_ASTC_10x8_KHR,
        .get_COMPRESSED_SRGB8_ALPHA8_ASTC_12x10_KHR = &get_COMPRESSED_SRGB8_ALPHA8_ASTC_12x10_KHR,
        .get_COMPRESSED_SRGB8_ALPHA8_ASTC_12x12_KHR = &get_COMPRESSED_SRGB8_ALPHA8_ASTC_12x12_KHR,
        .get_COMPRESSED_SRGB8_ALPHA8_ASTC_4x4_KHR = &get_COMPRESSED_SRGB8_ALPHA8_ASTC_4x4_KHR,
        .get_COMPRESSED_SRGB8_ALPHA8_ASTC_5x4_KHR = &get_COMPRESSED_SRGB8_ALPHA8_ASTC_5x4_KHR,
        .get_COMPRESSED_SRGB8_ALPHA8_ASTC_5x5_KHR = &get_COMPRESSED_SRGB8_ALPHA8_ASTC_5x5_KHR,
        .get_COMPRESSED_SRGB8_ALPHA8_ASTC_6x5_KHR = &get_COMPRESSED_SRGB8_ALPHA8_ASTC_6x5_KHR,
        .get_COMPRESSED_SRGB8_ALPHA8_ASTC_6x6_KHR = &get_COMPRESSED_SRGB8_ALPHA8_ASTC_6x6_KHR,
        .get_COMPRESSED_SRGB8_ALPHA8_ASTC_8x5_KHR = &get_COMPRESSED_SRGB8_ALPHA8_ASTC_8x5_KHR,
        .get_COMPRESSED_SRGB8_ALPHA8_ASTC_8x6_KHR = &get_COMPRESSED_SRGB8_ALPHA8_ASTC_8x6_KHR,
        .get_COMPRESSED_SRGB8_ALPHA8_ASTC_8x8_KHR = &get_COMPRESSED_SRGB8_ALPHA8_ASTC_8x8_KHR,

        .call_getSupportedProfiles = if (implemented.call_getSupportedProfiles) &call_getSupportedProfiles else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("WEBGL_compressed_texture_astc has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(WEBGL_compressed_texture_astcImpl, "init") and @hasDecl(WEBGL_compressed_texture_astcImpl, "initOwn")) @compileError("WEBGL_compressed_texture_astcImpl defines both init and initOwn");
        if (comptime @hasDecl(WEBGL_compressed_texture_astcImpl, "init")) return WEBGL_compressed_texture_astcImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(WEBGL_compressed_texture_astcImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try WEBGL_compressed_texture_astcImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(WEBGL_compressed_texture_astcImpl, "init")) return false;
        if (comptime @hasDecl(WEBGL_compressed_texture_astcImpl, "construction_args")) {
            inline for (WEBGL_compressed_texture_astcImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(WEBGL_compressed_texture_astcImpl, "deinit") and @hasDecl(WEBGL_compressed_texture_astcImpl, "deinitOwn")) @compileError("WEBGL_compressed_texture_astcImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(WEBGL_compressed_texture_astcImpl, "deinit")) return WEBGL_compressed_texture_astcImpl.deinit(instance);
        if (comptime @hasDecl(WEBGL_compressed_texture_astcImpl, "deinitOwn")) WEBGL_compressed_texture_astcImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "WEBGL_compressed_texture_astc")) {
            if (comptime @hasDecl(impls.WEBGL_compressed_texture_astc, "installHooks")) impls.WEBGL_compressed_texture_astc.installHooks();
        }
    }

    pub fn call_getSupportedProfiles(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_getSupportedProfiles) @compileError("WEBGL_compressed_texture_astcImpl declares no call_getSupportedProfiles: WEBGL_compressed_texture_astc.getSupportedProfiles is not implemented");
        return try WEBGL_compressed_texture_astcImpl.call_getSupportedProfiles(instance);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .call_getSupportedProfiles = false, // WEBGL_compressed_texture_astcImpl.call_getSupportedProfiles is a NotImplemented stub
    };
};
