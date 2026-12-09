//! Generated from: EXT_texture_filter_anisotropic.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const EXT_texture_filter_anisotropicImpl = @import("impls").EXT_texture_filter_anisotropic;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const GLenum = @import("typedefs").GLenum;

pub const EXT_texture_filter_anisotropic = struct {
    pub const Meta = struct {
        pub const name = "EXT_texture_filter_anisotropic";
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
        pub const properties = webidl.exposure.attributes("EXT_texture_filter_anisotropic", implemented, .{});

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Constants binding hints for V8Interface (JS name, getter fn name)
        pub const constants = .{
            .{ "TEXTURE_MAX_ANISOTROPY_EXT", "get_TEXTURE_MAX_ANISOTROPY_EXT" },
            .{ "MAX_TEXTURE_MAX_ANISOTROPY_EXT", "get_MAX_TEXTURE_MAX_ANISOTROPY_EXT" },
        };

        /// Methods defined/overridden by this interface
        pub const own_methods = .{};

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("EXT_texture_filter_anisotropic", implemented, .{});

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("EXT_texture_filter_anisotropic", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*EXT_texture_filter_anisotropicImpl.InternalState = null,
        },
    );

    // ========================================
    // Constants (static getters)
    // ========================================

    /// WebIDL constant: const GLenum TEXTURE_MAX_ANISOTROPY_EXT = 34046;
    pub fn get_TEXTURE_MAX_ANISOTROPY_EXT() GLenum {
        return 34046;
    }

    /// WebIDL constant: const GLenum MAX_TEXTURE_MAX_ANISOTROPY_EXT = 34047;
    pub fn get_MAX_TEXTURE_MAX_ANISOTROPY_EXT() GLenum {
        return 34047;
    }

    const delegates = .{
        .get_MAX_TEXTURE_MAX_ANISOTROPY_EXT = &get_MAX_TEXTURE_MAX_ANISOTROPY_EXT,
        .get_TEXTURE_MAX_ANISOTROPY_EXT = &get_TEXTURE_MAX_ANISOTROPY_EXT,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("EXT_texture_filter_anisotropic has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(EXT_texture_filter_anisotropicImpl, "init") and @hasDecl(EXT_texture_filter_anisotropicImpl, "initOwn")) @compileError("EXT_texture_filter_anisotropicImpl defines both init and initOwn");
        if (comptime @hasDecl(EXT_texture_filter_anisotropicImpl, "init")) return EXT_texture_filter_anisotropicImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(EXT_texture_filter_anisotropicImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try EXT_texture_filter_anisotropicImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(EXT_texture_filter_anisotropicImpl, "init")) return false;
        if (comptime @hasDecl(EXT_texture_filter_anisotropicImpl, "construction_args")) {
            inline for (EXT_texture_filter_anisotropicImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(EXT_texture_filter_anisotropicImpl, "deinit") and @hasDecl(EXT_texture_filter_anisotropicImpl, "deinitOwn")) @compileError("EXT_texture_filter_anisotropicImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(EXT_texture_filter_anisotropicImpl, "deinit")) return EXT_texture_filter_anisotropicImpl.deinit(instance);
        if (comptime @hasDecl(EXT_texture_filter_anisotropicImpl, "deinitOwn")) EXT_texture_filter_anisotropicImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "EXT_texture_filter_anisotropic")) {
            if (comptime @hasDecl(impls.EXT_texture_filter_anisotropic, "installHooks")) impls.EXT_texture_filter_anisotropic.installHooks();
        }
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{};
};
