//! Generated from: EXT_polygon_offset_clamp.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const EXT_polygon_offset_clampImpl = @import("impls").EXT_polygon_offset_clamp;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const GLenum = @import("typedefs").GLenum;
const GLfloat = @import("typedefs").GLfloat;

pub const EXT_polygon_offset_clamp = struct {
    pub const Meta = struct {
        pub const name = "EXT_polygon_offset_clamp";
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
        pub const properties = webidl.exposure.attributes("EXT_polygon_offset_clamp", implemented, .{});

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "polygonOffsetClampEXT", "call_polygonOffsetClampEXT", 3 },
        });

        /// Constants binding hints for V8Interface (JS name, getter fn name)
        pub const constants = .{
            .{ "POLYGON_OFFSET_CLAMP_EXT", "get_POLYGON_OFFSET_CLAMP_EXT" },
        };

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "polygonOffsetClampEXT",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("EXT_polygon_offset_clamp", implemented, .{});

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("EXT_polygon_offset_clamp", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*EXT_polygon_offset_clampImpl.InternalState = null,
        },
    );

    // ========================================
    // Constants (static getters)
    // ========================================

    /// WebIDL constant: const GLenum POLYGON_OFFSET_CLAMP_EXT = 36379;
    pub fn get_POLYGON_OFFSET_CLAMP_EXT() GLenum {
        return 36379;
    }

    const delegates = .{
        .get_POLYGON_OFFSET_CLAMP_EXT = &get_POLYGON_OFFSET_CLAMP_EXT,

        .call_polygonOffsetClampEXT = if (implemented.call_polygonOffsetClampEXT) &call_polygonOffsetClampEXT else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("EXT_polygon_offset_clamp has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(EXT_polygon_offset_clampImpl, "init") and @hasDecl(EXT_polygon_offset_clampImpl, "initOwn")) @compileError("EXT_polygon_offset_clampImpl defines both init and initOwn");
        if (comptime @hasDecl(EXT_polygon_offset_clampImpl, "init")) return EXT_polygon_offset_clampImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(EXT_polygon_offset_clampImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try EXT_polygon_offset_clampImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(EXT_polygon_offset_clampImpl, "init")) return false;
        if (comptime @hasDecl(EXT_polygon_offset_clampImpl, "construction_args")) {
            inline for (EXT_polygon_offset_clampImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(EXT_polygon_offset_clampImpl, "deinit") and @hasDecl(EXT_polygon_offset_clampImpl, "deinitOwn")) @compileError("EXT_polygon_offset_clampImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(EXT_polygon_offset_clampImpl, "deinit")) return EXT_polygon_offset_clampImpl.deinit(instance);
        if (comptime @hasDecl(EXT_polygon_offset_clampImpl, "deinitOwn")) EXT_polygon_offset_clampImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "EXT_polygon_offset_clamp")) {
            if (comptime @hasDecl(impls.EXT_polygon_offset_clamp, "installHooks")) impls.EXT_polygon_offset_clamp.installHooks();
        }
    }

    pub fn call_polygonOffsetClampEXT(instance: *runtime.Instance, factor: GLfloat, units: GLfloat, clamp: GLfloat) anyerror!void {
        if (comptime !implemented.call_polygonOffsetClampEXT) @compileError("EXT_polygon_offset_clampImpl declares no call_polygonOffsetClampEXT: EXT_polygon_offset_clamp.polygonOffsetClampEXT is not implemented");

        return try EXT_polygon_offset_clampImpl.call_polygonOffsetClampEXT(instance, factor, units, clamp);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .call_polygonOffsetClampEXT = false, // EXT_polygon_offset_clampImpl.call_polygonOffsetClampEXT is a NotImplemented stub
    };
};
