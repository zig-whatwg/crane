//! Generated from: html.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const MediaErrorImpl = @import("impls").MediaError;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const DOMString = @import("typedefs").DOMString;

pub const MediaError = struct {
    pub const Meta = struct {
        pub const name = "MediaError";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("MediaError", implemented, .{
            .{ "code", "get_code", null },
            .{ "message", "get_message", null },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Constants binding hints for V8Interface (JS name, getter fn name)
        pub const constants = .{
            .{ "MEDIA_ERR_ABORTED", "get_MEDIA_ERR_ABORTED" },
            .{ "MEDIA_ERR_NETWORK", "get_MEDIA_ERR_NETWORK" },
            .{ "MEDIA_ERR_DECODE", "get_MEDIA_ERR_DECODE" },
            .{ "MEDIA_ERR_SRC_NOT_SUPPORTED", "get_MEDIA_ERR_SRC_NOT_SUPPORTED" },
        };

        /// Methods defined/overridden by this interface
        pub const own_methods = .{};

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("MediaError", implemented, .{
            .{ "code", "get_code", null },
            .{ "message", "get_message", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("MediaError", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            code: u16 = undefined,
            message: runtime.DOMString = undefined,
            _internal: ?*MediaErrorImpl.InternalState = null,
        },
    );

    // ========================================
    // Constants (static getters)
    // ========================================

    /// WebIDL constant: const unsigned short MEDIA_ERR_ABORTED = 1;
    pub fn get_MEDIA_ERR_ABORTED() u16 {
        return 1;
    }

    /// WebIDL constant: const unsigned short MEDIA_ERR_NETWORK = 2;
    pub fn get_MEDIA_ERR_NETWORK() u16 {
        return 2;
    }

    /// WebIDL constant: const unsigned short MEDIA_ERR_DECODE = 3;
    pub fn get_MEDIA_ERR_DECODE() u16 {
        return 3;
    }

    /// WebIDL constant: const unsigned short MEDIA_ERR_SRC_NOT_SUPPORTED = 4;
    pub fn get_MEDIA_ERR_SRC_NOT_SUPPORTED() u16 {
        return 4;
    }

    const delegates = .{
        .get_MEDIA_ERR_ABORTED = &get_MEDIA_ERR_ABORTED,
        .get_MEDIA_ERR_DECODE = &get_MEDIA_ERR_DECODE,
        .get_MEDIA_ERR_NETWORK = &get_MEDIA_ERR_NETWORK,
        .get_MEDIA_ERR_SRC_NOT_SUPPORTED = &get_MEDIA_ERR_SRC_NOT_SUPPORTED,
        .get_code = if (implemented.get_code) &get_code else null,
        .get_message = if (implemented.get_message) &get_message else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("MediaError has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(MediaErrorImpl, "init") and @hasDecl(MediaErrorImpl, "initOwn")) @compileError("MediaErrorImpl defines both init and initOwn");
        if (comptime @hasDecl(MediaErrorImpl, "init")) return MediaErrorImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(MediaErrorImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try MediaErrorImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(MediaErrorImpl, "init")) return false;
        if (comptime @hasDecl(MediaErrorImpl, "construction_args")) {
            inline for (MediaErrorImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(MediaErrorImpl, "deinit") and @hasDecl(MediaErrorImpl, "deinitOwn")) @compileError("MediaErrorImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(MediaErrorImpl, "deinit")) return MediaErrorImpl.deinit(instance);
        if (comptime @hasDecl(MediaErrorImpl, "deinitOwn")) MediaErrorImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "MediaError")) {
            if (comptime @hasDecl(impls.MediaError, "installHooks")) impls.MediaError.installHooks();
        }
    }

    pub fn get_code(instance: *runtime.Instance) anyerror!u16 {
        if (comptime !implemented.get_code) @compileError("MediaErrorImpl declares no get_code: MediaError.code is not implemented");
        return try MediaErrorImpl.get_code(instance);
    }

    pub fn get_message(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_message) @compileError("MediaErrorImpl declares no get_message: MediaError.message is not implemented");
        return try MediaErrorImpl.get_message(instance);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_code = @hasDecl(MediaErrorImpl, "get_code"),
        .get_message = @hasDecl(MediaErrorImpl, "get_message"),
    };
};
