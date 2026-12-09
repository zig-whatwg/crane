//! Generated from: OES_shader_multisample_interpolation.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const OES_shader_multisample_interpolationImpl = @import("impls").OES_shader_multisample_interpolation;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const GLenum = @import("typedefs").GLenum;

pub const OES_shader_multisample_interpolation = struct {
    pub const Meta = struct {
        pub const name = "OES_shader_multisample_interpolation";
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
        pub const properties = webidl.exposure.attributes("OES_shader_multisample_interpolation", implemented, .{});

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Constants binding hints for V8Interface (JS name, getter fn name)
        pub const constants = .{
            .{ "MIN_FRAGMENT_INTERPOLATION_OFFSET_OES", "get_MIN_FRAGMENT_INTERPOLATION_OFFSET_OES" },
            .{ "MAX_FRAGMENT_INTERPOLATION_OFFSET_OES", "get_MAX_FRAGMENT_INTERPOLATION_OFFSET_OES" },
            .{ "FRAGMENT_INTERPOLATION_OFFSET_BITS_OES", "get_FRAGMENT_INTERPOLATION_OFFSET_BITS_OES" },
        };

        /// Methods defined/overridden by this interface
        pub const own_methods = .{};

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("OES_shader_multisample_interpolation", implemented, .{});

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("OES_shader_multisample_interpolation", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*OES_shader_multisample_interpolationImpl.InternalState = null,
        },
    );

    // ========================================
    // Constants (static getters)
    // ========================================

    /// WebIDL constant: const GLenum MIN_FRAGMENT_INTERPOLATION_OFFSET_OES = 36443;
    pub fn get_MIN_FRAGMENT_INTERPOLATION_OFFSET_OES() GLenum {
        return 36443;
    }

    /// WebIDL constant: const GLenum MAX_FRAGMENT_INTERPOLATION_OFFSET_OES = 36444;
    pub fn get_MAX_FRAGMENT_INTERPOLATION_OFFSET_OES() GLenum {
        return 36444;
    }

    /// WebIDL constant: const GLenum FRAGMENT_INTERPOLATION_OFFSET_BITS_OES = 36445;
    pub fn get_FRAGMENT_INTERPOLATION_OFFSET_BITS_OES() GLenum {
        return 36445;
    }

    const delegates = .{
        .get_FRAGMENT_INTERPOLATION_OFFSET_BITS_OES = &get_FRAGMENT_INTERPOLATION_OFFSET_BITS_OES,
        .get_MAX_FRAGMENT_INTERPOLATION_OFFSET_OES = &get_MAX_FRAGMENT_INTERPOLATION_OFFSET_OES,
        .get_MIN_FRAGMENT_INTERPOLATION_OFFSET_OES = &get_MIN_FRAGMENT_INTERPOLATION_OFFSET_OES,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("OES_shader_multisample_interpolation has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(OES_shader_multisample_interpolationImpl, "init") and @hasDecl(OES_shader_multisample_interpolationImpl, "initOwn")) @compileError("OES_shader_multisample_interpolationImpl defines both init and initOwn");
        if (comptime @hasDecl(OES_shader_multisample_interpolationImpl, "init")) return OES_shader_multisample_interpolationImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(OES_shader_multisample_interpolationImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try OES_shader_multisample_interpolationImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(OES_shader_multisample_interpolationImpl, "init")) return false;
        if (comptime @hasDecl(OES_shader_multisample_interpolationImpl, "construction_args")) {
            inline for (OES_shader_multisample_interpolationImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(OES_shader_multisample_interpolationImpl, "deinit") and @hasDecl(OES_shader_multisample_interpolationImpl, "deinitOwn")) @compileError("OES_shader_multisample_interpolationImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(OES_shader_multisample_interpolationImpl, "deinit")) return OES_shader_multisample_interpolationImpl.deinit(instance);
        if (comptime @hasDecl(OES_shader_multisample_interpolationImpl, "deinitOwn")) OES_shader_multisample_interpolationImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "OES_shader_multisample_interpolation")) {
            if (comptime @hasDecl(impls.OES_shader_multisample_interpolation, "installHooks")) impls.OES_shader_multisample_interpolation.installHooks();
        }
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{};
};
