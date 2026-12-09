//! Generated from: EXT_clip_control.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const EXT_clip_controlImpl = @import("impls").EXT_clip_control;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const GLenum = @import("typedefs").GLenum;

pub const EXT_clip_control = struct {
    pub const Meta = struct {
        pub const name = "EXT_clip_control";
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
        pub const properties = webidl.exposure.attributes("EXT_clip_control", implemented, .{});

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "clipControlEXT", "call_clipControlEXT", 2 },
        });

        /// Constants binding hints for V8Interface (JS name, getter fn name)
        pub const constants = .{
            .{ "LOWER_LEFT_EXT", "get_LOWER_LEFT_EXT" },
            .{ "UPPER_LEFT_EXT", "get_UPPER_LEFT_EXT" },
            .{ "NEGATIVE_ONE_TO_ONE_EXT", "get_NEGATIVE_ONE_TO_ONE_EXT" },
            .{ "ZERO_TO_ONE_EXT", "get_ZERO_TO_ONE_EXT" },
            .{ "CLIP_ORIGIN_EXT", "get_CLIP_ORIGIN_EXT" },
            .{ "CLIP_DEPTH_MODE_EXT", "get_CLIP_DEPTH_MODE_EXT" },
        };

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "clipControlEXT",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("EXT_clip_control", implemented, .{});

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("EXT_clip_control", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*EXT_clip_controlImpl.InternalState = null,
        },
    );

    // ========================================
    // Constants (static getters)
    // ========================================

    /// WebIDL constant: const GLenum LOWER_LEFT_EXT = 36001;
    pub fn get_LOWER_LEFT_EXT() GLenum {
        return 36001;
    }

    /// WebIDL constant: const GLenum UPPER_LEFT_EXT = 36002;
    pub fn get_UPPER_LEFT_EXT() GLenum {
        return 36002;
    }

    /// WebIDL constant: const GLenum NEGATIVE_ONE_TO_ONE_EXT = 37726;
    pub fn get_NEGATIVE_ONE_TO_ONE_EXT() GLenum {
        return 37726;
    }

    /// WebIDL constant: const GLenum ZERO_TO_ONE_EXT = 37727;
    pub fn get_ZERO_TO_ONE_EXT() GLenum {
        return 37727;
    }

    /// WebIDL constant: const GLenum CLIP_ORIGIN_EXT = 37724;
    pub fn get_CLIP_ORIGIN_EXT() GLenum {
        return 37724;
    }

    /// WebIDL constant: const GLenum CLIP_DEPTH_MODE_EXT = 37725;
    pub fn get_CLIP_DEPTH_MODE_EXT() GLenum {
        return 37725;
    }

    const delegates = .{
        .get_CLIP_DEPTH_MODE_EXT = &get_CLIP_DEPTH_MODE_EXT,
        .get_CLIP_ORIGIN_EXT = &get_CLIP_ORIGIN_EXT,
        .get_LOWER_LEFT_EXT = &get_LOWER_LEFT_EXT,
        .get_NEGATIVE_ONE_TO_ONE_EXT = &get_NEGATIVE_ONE_TO_ONE_EXT,
        .get_UPPER_LEFT_EXT = &get_UPPER_LEFT_EXT,
        .get_ZERO_TO_ONE_EXT = &get_ZERO_TO_ONE_EXT,

        .call_clipControlEXT = if (implemented.call_clipControlEXT) &call_clipControlEXT else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("EXT_clip_control has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(EXT_clip_controlImpl, "init") and @hasDecl(EXT_clip_controlImpl, "initOwn")) @compileError("EXT_clip_controlImpl defines both init and initOwn");
        if (comptime @hasDecl(EXT_clip_controlImpl, "init")) return EXT_clip_controlImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(EXT_clip_controlImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try EXT_clip_controlImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(EXT_clip_controlImpl, "init")) return false;
        if (comptime @hasDecl(EXT_clip_controlImpl, "construction_args")) {
            inline for (EXT_clip_controlImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(EXT_clip_controlImpl, "deinit") and @hasDecl(EXT_clip_controlImpl, "deinitOwn")) @compileError("EXT_clip_controlImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(EXT_clip_controlImpl, "deinit")) return EXT_clip_controlImpl.deinit(instance);
        if (comptime @hasDecl(EXT_clip_controlImpl, "deinitOwn")) EXT_clip_controlImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "EXT_clip_control")) {
            if (comptime @hasDecl(impls.EXT_clip_control, "installHooks")) impls.EXT_clip_control.installHooks();
        }
    }

    pub fn call_clipControlEXT(instance: *runtime.Instance, origin: GLenum, depth: GLenum) anyerror!void {
        if (comptime !implemented.call_clipControlEXT) @compileError("EXT_clip_controlImpl declares no call_clipControlEXT: EXT_clip_control.clipControlEXT is not implemented");

        return try EXT_clip_controlImpl.call_clipControlEXT(instance, origin, depth);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .call_clipControlEXT = false, // EXT_clip_controlImpl.call_clipControlEXT is a NotImplemented stub
    };
};
