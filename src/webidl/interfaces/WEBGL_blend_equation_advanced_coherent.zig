//! Generated from: WEBGL_blend_equation_advanced_coherent.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const WEBGL_blend_equation_advanced_coherentImpl = @import("impls").WEBGL_blend_equation_advanced_coherent;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const GLenum = @import("typedefs").GLenum;

pub const WEBGL_blend_equation_advanced_coherent = struct {
    pub const Meta = struct {
        pub const name = "WEBGL_blend_equation_advanced_coherent";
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
        pub const properties = webidl.exposure.attributes("WEBGL_blend_equation_advanced_coherent", implemented, .{});

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Constants binding hints for V8Interface (JS name, getter fn name)
        pub const constants = .{
            .{ "MULTIPLY", "get_MULTIPLY" },
            .{ "SCREEN", "get_SCREEN" },
            .{ "OVERLAY", "get_OVERLAY" },
            .{ "DARKEN", "get_DARKEN" },
            .{ "LIGHTEN", "get_LIGHTEN" },
            .{ "COLORDODGE", "get_COLORDODGE" },
            .{ "COLORBURN", "get_COLORBURN" },
            .{ "HARDLIGHT", "get_HARDLIGHT" },
            .{ "SOFTLIGHT", "get_SOFTLIGHT" },
            .{ "DIFFERENCE", "get_DIFFERENCE" },
            .{ "EXCLUSION", "get_EXCLUSION" },
            .{ "HSL_HUE", "get_HSL_HUE" },
            .{ "HSL_SATURATION", "get_HSL_SATURATION" },
            .{ "HSL_COLOR", "get_HSL_COLOR" },
            .{ "HSL_LUMINOSITY", "get_HSL_LUMINOSITY" },
        };

        /// Methods defined/overridden by this interface
        pub const own_methods = .{};

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("WEBGL_blend_equation_advanced_coherent", implemented, .{});

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("WEBGL_blend_equation_advanced_coherent", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*WEBGL_blend_equation_advanced_coherentImpl.InternalState = null,
        },
    );

    // ========================================
    // Constants (static getters)
    // ========================================

    /// WebIDL constant: const GLenum MULTIPLY = 37524;
    pub fn get_MULTIPLY() GLenum {
        return 37524;
    }

    /// WebIDL constant: const GLenum SCREEN = 37525;
    pub fn get_SCREEN() GLenum {
        return 37525;
    }

    /// WebIDL constant: const GLenum OVERLAY = 37526;
    pub fn get_OVERLAY() GLenum {
        return 37526;
    }

    /// WebIDL constant: const GLenum DARKEN = 37527;
    pub fn get_DARKEN() GLenum {
        return 37527;
    }

    /// WebIDL constant: const GLenum LIGHTEN = 37528;
    pub fn get_LIGHTEN() GLenum {
        return 37528;
    }

    /// WebIDL constant: const GLenum COLORDODGE = 37529;
    pub fn get_COLORDODGE() GLenum {
        return 37529;
    }

    /// WebIDL constant: const GLenum COLORBURN = 37530;
    pub fn get_COLORBURN() GLenum {
        return 37530;
    }

    /// WebIDL constant: const GLenum HARDLIGHT = 37531;
    pub fn get_HARDLIGHT() GLenum {
        return 37531;
    }

    /// WebIDL constant: const GLenum SOFTLIGHT = 37532;
    pub fn get_SOFTLIGHT() GLenum {
        return 37532;
    }

    /// WebIDL constant: const GLenum DIFFERENCE = 37534;
    pub fn get_DIFFERENCE() GLenum {
        return 37534;
    }

    /// WebIDL constant: const GLenum EXCLUSION = 37536;
    pub fn get_EXCLUSION() GLenum {
        return 37536;
    }

    /// WebIDL constant: const GLenum HSL_HUE = 37549;
    pub fn get_HSL_HUE() GLenum {
        return 37549;
    }

    /// WebIDL constant: const GLenum HSL_SATURATION = 37550;
    pub fn get_HSL_SATURATION() GLenum {
        return 37550;
    }

    /// WebIDL constant: const GLenum HSL_COLOR = 37551;
    pub fn get_HSL_COLOR() GLenum {
        return 37551;
    }

    /// WebIDL constant: const GLenum HSL_LUMINOSITY = 37552;
    pub fn get_HSL_LUMINOSITY() GLenum {
        return 37552;
    }

    const delegates = .{
        .get_COLORBURN = &get_COLORBURN,
        .get_COLORDODGE = &get_COLORDODGE,
        .get_DARKEN = &get_DARKEN,
        .get_DIFFERENCE = &get_DIFFERENCE,
        .get_EXCLUSION = &get_EXCLUSION,
        .get_HARDLIGHT = &get_HARDLIGHT,
        .get_HSL_COLOR = &get_HSL_COLOR,
        .get_HSL_HUE = &get_HSL_HUE,
        .get_HSL_LUMINOSITY = &get_HSL_LUMINOSITY,
        .get_HSL_SATURATION = &get_HSL_SATURATION,
        .get_LIGHTEN = &get_LIGHTEN,
        .get_MULTIPLY = &get_MULTIPLY,
        .get_OVERLAY = &get_OVERLAY,
        .get_SCREEN = &get_SCREEN,
        .get_SOFTLIGHT = &get_SOFTLIGHT,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("WEBGL_blend_equation_advanced_coherent has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(WEBGL_blend_equation_advanced_coherentImpl, "init") and @hasDecl(WEBGL_blend_equation_advanced_coherentImpl, "initOwn")) @compileError("WEBGL_blend_equation_advanced_coherentImpl defines both init and initOwn");
        if (comptime @hasDecl(WEBGL_blend_equation_advanced_coherentImpl, "init")) return WEBGL_blend_equation_advanced_coherentImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(WEBGL_blend_equation_advanced_coherentImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try WEBGL_blend_equation_advanced_coherentImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(WEBGL_blend_equation_advanced_coherentImpl, "init")) return false;
        if (comptime @hasDecl(WEBGL_blend_equation_advanced_coherentImpl, "construction_args")) {
            inline for (WEBGL_blend_equation_advanced_coherentImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(WEBGL_blend_equation_advanced_coherentImpl, "deinit") and @hasDecl(WEBGL_blend_equation_advanced_coherentImpl, "deinitOwn")) @compileError("WEBGL_blend_equation_advanced_coherentImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(WEBGL_blend_equation_advanced_coherentImpl, "deinit")) return WEBGL_blend_equation_advanced_coherentImpl.deinit(instance);
        if (comptime @hasDecl(WEBGL_blend_equation_advanced_coherentImpl, "deinitOwn")) WEBGL_blend_equation_advanced_coherentImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "WEBGL_blend_equation_advanced_coherent")) {
            if (comptime @hasDecl(impls.WEBGL_blend_equation_advanced_coherent, "installHooks")) impls.WEBGL_blend_equation_advanced_coherent.installHooks();
        }
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{};
};
