//! Generated from: window-management.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const ScreenDetailedImpl = @import("impls").ScreenDetailed;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const Screen = @import("interfaces").Screen;
const EventHandler = @import("typedefs").EventHandler;
const ScreenOrientation = @import("interfaces").ScreenOrientation;
const DOMString = @import("typedefs").DOMString;

pub const ScreenDetailed = struct {
    pub const Meta = struct {
        pub const name = "ScreenDetailed";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = Screen.State;
        pub const ParentInterface = Screen;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
            .{ .name = "SecureContext" },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("ScreenDetailed", implemented, .{
            .{ "availLeft", "get_availLeft", null },
            .{ "availTop", "get_availTop", null },
            .{ "left", "get_left", null },
            .{ "top", "get_top", null },
            .{ "isPrimary", "get_isPrimary", null },
            .{ "isInternal", "get_isInternal", null },
            .{ "devicePixelRatio", "get_devicePixelRatio", null },
            .{ "label", "get_label", null },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Methods defined/overridden by this interface
        pub const own_methods = .{};

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("ScreenDetailed", implemented, .{
            .{ "availLeft", "get_availLeft", null },
            .{ "availTop", "get_availTop", null },
            .{ "left", "get_left", null },
            .{ "top", "get_top", null },
            .{ "isPrimary", "get_isPrimary", null },
            .{ "isInternal", "get_isInternal", null },
            .{ "devicePixelRatio", "get_devicePixelRatio", null },
            .{ "label", "get_label", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("ScreenDetailed", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*ScreenDetailedImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_availLeft = if (implemented.get_availLeft) &get_availLeft else null,
        .get_availTop = if (implemented.get_availTop) &get_availTop else null,
        .get_devicePixelRatio = if (implemented.get_devicePixelRatio) &get_devicePixelRatio else null,
        .get_isInternal = if (implemented.get_isInternal) &get_isInternal else null,
        .get_isPrimary = if (implemented.get_isPrimary) &get_isPrimary else null,
        .get_label = if (implemented.get_label) &get_label else null,
        .get_left = if (implemented.get_left) &get_left else null,
        .get_top = if (implemented.get_top) &get_top else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("ScreenDetailed has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(ScreenDetailedImpl, "init") and @hasDecl(ScreenDetailedImpl, "initOwn")) @compileError("ScreenDetailedImpl defines both init and initOwn");
        if (comptime @hasDecl(ScreenDetailedImpl, "init")) return ScreenDetailedImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(ScreenDetailedImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try ScreenDetailedImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(ScreenDetailedImpl, "init")) return false;
        if (comptime @hasDecl(ScreenDetailedImpl, "construction_args")) {
            inline for (ScreenDetailedImpl.construction_args) |arg| {
                if (comptime std.mem.eql(u8, arg, name)) return true;
            }
        }
        return Meta.ParentInterface.takesConstructionArg(name);
    }

    /// The vtable's destructor: the destruction chain.
    pub fn deinit(instance: *runtime.Instance) void {
        deinitChain(instance);
    }

    /// The destruction chain: the impl's own part (`deinitOwn`), then the
    /// parent interface's - construction in reverse. An impl that still
    /// defines `deinit` chains by hand.
    pub inline fn deinitChain(instance: *runtime.Instance) void {
        if (comptime @hasDecl(ScreenDetailedImpl, "deinit") and @hasDecl(ScreenDetailedImpl, "deinitOwn")) @compileError("ScreenDetailedImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(ScreenDetailedImpl, "deinit")) return ScreenDetailedImpl.deinit(instance);
        if (comptime @hasDecl(ScreenDetailedImpl, "deinitOwn")) ScreenDetailedImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "ScreenDetailed")) {
            if (comptime @hasDecl(impls.ScreenDetailed, "installHooks")) impls.ScreenDetailed.installHooks();
        }
    }

    pub fn get_availLeft(instance: *runtime.Instance) anyerror!i32 {
        if (comptime !implemented.get_availLeft) @compileError("ScreenDetailedImpl declares no get_availLeft: ScreenDetailed.availLeft is not implemented");
        return try ScreenDetailedImpl.get_availLeft(instance);
    }

    pub fn get_availTop(instance: *runtime.Instance) anyerror!i32 {
        if (comptime !implemented.get_availTop) @compileError("ScreenDetailedImpl declares no get_availTop: ScreenDetailed.availTop is not implemented");
        return try ScreenDetailedImpl.get_availTop(instance);
    }

    pub fn get_left(instance: *runtime.Instance) anyerror!i32 {
        if (comptime !implemented.get_left) @compileError("ScreenDetailedImpl declares no get_left: ScreenDetailed.left is not implemented");
        return try ScreenDetailedImpl.get_left(instance);
    }

    pub fn get_top(instance: *runtime.Instance) anyerror!i32 {
        if (comptime !implemented.get_top) @compileError("ScreenDetailedImpl declares no get_top: ScreenDetailed.top is not implemented");
        return try ScreenDetailedImpl.get_top(instance);
    }

    pub fn get_isPrimary(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_isPrimary) @compileError("ScreenDetailedImpl declares no get_isPrimary: ScreenDetailed.isPrimary is not implemented");
        return try ScreenDetailedImpl.get_isPrimary(instance);
    }

    pub fn get_isInternal(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_isInternal) @compileError("ScreenDetailedImpl declares no get_isInternal: ScreenDetailed.isInternal is not implemented");
        return try ScreenDetailedImpl.get_isInternal(instance);
    }

    pub fn get_devicePixelRatio(instance: *runtime.Instance) anyerror!f32 {
        if (comptime !implemented.get_devicePixelRatio) @compileError("ScreenDetailedImpl declares no get_devicePixelRatio: ScreenDetailed.devicePixelRatio is not implemented");
        return try ScreenDetailedImpl.get_devicePixelRatio(instance);
    }

    pub fn get_label(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_label) @compileError("ScreenDetailedImpl declares no get_label: ScreenDetailed.label is not implemented");
        return try ScreenDetailedImpl.get_label(instance);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_availLeft = false, // ScreenDetailedImpl.get_availLeft is a NotImplemented stub
        .get_availTop = false, // ScreenDetailedImpl.get_availTop is a NotImplemented stub
        .get_left = false, // ScreenDetailedImpl.get_left is a NotImplemented stub
        .get_top = false, // ScreenDetailedImpl.get_top is a NotImplemented stub
        .get_isPrimary = false, // ScreenDetailedImpl.get_isPrimary is a NotImplemented stub
        .get_isInternal = false, // ScreenDetailedImpl.get_isInternal is a NotImplemented stub
        .get_devicePixelRatio = false, // ScreenDetailedImpl.get_devicePixelRatio is a NotImplemented stub
        .get_label = false, // ScreenDetailedImpl.get_label is a NotImplemented stub
    };
};
