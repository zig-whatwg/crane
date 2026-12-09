//! Generated from: WEBGL_blend_func_extended.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const WEBGL_blend_func_extendedImpl = @import("impls").WEBGL_blend_func_extended;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const GLenum = @import("typedefs").GLenum;

pub const WEBGL_blend_func_extended = struct {
    pub const Meta = struct {
        pub const name = "WEBGL_blend_func_extended";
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
        pub const properties = webidl.exposure.attributes("WEBGL_blend_func_extended", implemented, .{});

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Constants binding hints for V8Interface (JS name, getter fn name)
        pub const constants = .{
            .{ "SRC1_COLOR_WEBGL", "get_SRC1_COLOR_WEBGL" },
            .{ "SRC1_ALPHA_WEBGL", "get_SRC1_ALPHA_WEBGL" },
            .{ "ONE_MINUS_SRC1_COLOR_WEBGL", "get_ONE_MINUS_SRC1_COLOR_WEBGL" },
            .{ "ONE_MINUS_SRC1_ALPHA_WEBGL", "get_ONE_MINUS_SRC1_ALPHA_WEBGL" },
            .{ "MAX_DUAL_SOURCE_DRAW_BUFFERS_WEBGL", "get_MAX_DUAL_SOURCE_DRAW_BUFFERS_WEBGL" },
        };

        /// Methods defined/overridden by this interface
        pub const own_methods = .{};

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("WEBGL_blend_func_extended", implemented, .{});

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("WEBGL_blend_func_extended", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*WEBGL_blend_func_extendedImpl.InternalState = null,
        },
    );

    // ========================================
    // Constants (static getters)
    // ========================================

    /// WebIDL constant: const GLenum SRC1_COLOR_WEBGL = 35065;
    pub fn get_SRC1_COLOR_WEBGL() GLenum {
        return 35065;
    }

    /// WebIDL constant: const GLenum SRC1_ALPHA_WEBGL = 34185;
    pub fn get_SRC1_ALPHA_WEBGL() GLenum {
        return 34185;
    }

    /// WebIDL constant: const GLenum ONE_MINUS_SRC1_COLOR_WEBGL = 35066;
    pub fn get_ONE_MINUS_SRC1_COLOR_WEBGL() GLenum {
        return 35066;
    }

    /// WebIDL constant: const GLenum ONE_MINUS_SRC1_ALPHA_WEBGL = 35067;
    pub fn get_ONE_MINUS_SRC1_ALPHA_WEBGL() GLenum {
        return 35067;
    }

    /// WebIDL constant: const GLenum MAX_DUAL_SOURCE_DRAW_BUFFERS_WEBGL = 35068;
    pub fn get_MAX_DUAL_SOURCE_DRAW_BUFFERS_WEBGL() GLenum {
        return 35068;
    }

    const delegates = .{
        .get_MAX_DUAL_SOURCE_DRAW_BUFFERS_WEBGL = &get_MAX_DUAL_SOURCE_DRAW_BUFFERS_WEBGL,
        .get_ONE_MINUS_SRC1_ALPHA_WEBGL = &get_ONE_MINUS_SRC1_ALPHA_WEBGL,
        .get_ONE_MINUS_SRC1_COLOR_WEBGL = &get_ONE_MINUS_SRC1_COLOR_WEBGL,
        .get_SRC1_ALPHA_WEBGL = &get_SRC1_ALPHA_WEBGL,
        .get_SRC1_COLOR_WEBGL = &get_SRC1_COLOR_WEBGL,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("WEBGL_blend_func_extended has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(WEBGL_blend_func_extendedImpl, "init") and @hasDecl(WEBGL_blend_func_extendedImpl, "initOwn")) @compileError("WEBGL_blend_func_extendedImpl defines both init and initOwn");
        if (comptime @hasDecl(WEBGL_blend_func_extendedImpl, "init")) return WEBGL_blend_func_extendedImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(WEBGL_blend_func_extendedImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try WEBGL_blend_func_extendedImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(WEBGL_blend_func_extendedImpl, "init")) return false;
        if (comptime @hasDecl(WEBGL_blend_func_extendedImpl, "construction_args")) {
            inline for (WEBGL_blend_func_extendedImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(WEBGL_blend_func_extendedImpl, "deinit") and @hasDecl(WEBGL_blend_func_extendedImpl, "deinitOwn")) @compileError("WEBGL_blend_func_extendedImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(WEBGL_blend_func_extendedImpl, "deinit")) return WEBGL_blend_func_extendedImpl.deinit(instance);
        if (comptime @hasDecl(WEBGL_blend_func_extendedImpl, "deinitOwn")) WEBGL_blend_func_extendedImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "WEBGL_blend_func_extended")) {
            if (comptime @hasDecl(impls.WEBGL_blend_func_extended, "installHooks")) impls.WEBGL_blend_func_extended.installHooks();
        }
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{};
};
