//! Generated from: cssom-view.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const ScreenImpl = @import("impls").Screen;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const ScreenOrientation = @import("interfaces").ScreenOrientation;
const EventHandler = @import("typedefs").EventHandler;

pub const Screen = struct {
    pub const Meta = struct {
        pub const name = "Screen";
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
        pub const properties = webidl.exposure.attributes("Screen", implemented, .{
            .{ "availWidth", "get_availWidth", null },
            .{ "availHeight", "get_availHeight", null },
            .{ "width", "get_width", null },
            .{ "height", "get_height", null },
            .{ "colorDepth", "get_colorDepth", null },
            .{ "pixelDepth", "get_pixelDepth", null },
            .{ "orientation", "get_orientation", null },
            .{ "isExtended", "get_isExtended", null },
            .{ "onchange", "get_onchange", "set_onchange" },
        });

        /// [SameObject] attributes whose child the owner keeps (in its State, its rare
        /// data or its impl): the binding ties the child's wrapper to the owner's.
        pub const same_object_attributes = .{
            "orientation",
        };

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Methods defined/overridden by this interface
        pub const own_methods = .{};

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("Screen", implemented, .{
            .{ "availWidth", "get_availWidth", null },
            .{ "availHeight", "get_availHeight", null },
            .{ "width", "get_width", null },
            .{ "height", "get_height", null },
            .{ "colorDepth", "get_colorDepth", null },
            .{ "pixelDepth", "get_pixelDepth", null },
            .{ "orientation", "get_orientation", null },
            .{ "isExtended", "get_isExtended", null },
            .{ "onchange", "get_onchange", "set_onchange" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("Screen", implemented, .{});

        pub const has_constructor = false;

        /// [SecureContext] members - their own, their partial interface's or
        /// their mixin's: hidden in a realm that is not a secure context
        /// (WebIDL 3.3.13).
        pub const secure_context_members = .{
            "isExtended",
            "onchange",
        };
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            cached_orientation: ?*runtime.Instance = null,
            _internal: ?*ScreenImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_availHeight = if (implemented.get_availHeight) &get_availHeight else null,
        .get_availWidth = if (implemented.get_availWidth) &get_availWidth else null,
        .get_colorDepth = if (implemented.get_colorDepth) &get_colorDepth else null,
        .get_height = if (implemented.get_height) &get_height else null,
        .get_isExtended = if (implemented.get_isExtended) &get_isExtended else null,
        .get_onchange = if (implemented.get_onchange) &get_onchange else null,
        .get_orientation = if (implemented.get_orientation) &get_orientation else null,
        .get_pixelDepth = if (implemented.get_pixelDepth) &get_pixelDepth else null,
        .get_width = if (implemented.get_width) &get_width else null,

        .set_onchange = if (implemented.set_onchange) &set_onchange else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("Screen has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(ScreenImpl, "init") and @hasDecl(ScreenImpl, "initOwn")) @compileError("ScreenImpl defines both init and initOwn");
        if (comptime @hasDecl(ScreenImpl, "init")) return ScreenImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(ScreenImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try ScreenImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(ScreenImpl, "init")) return false;
        if (comptime @hasDecl(ScreenImpl, "construction_args")) {
            inline for (ScreenImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(ScreenImpl, "deinit") and @hasDecl(ScreenImpl, "deinitOwn")) @compileError("ScreenImpl defines both deinit and deinitOwn");
        @import("dom").same_object_cache.end(State, instance);
        if (comptime @hasDecl(ScreenImpl, "deinit")) return ScreenImpl.deinit(instance);
        if (comptime @hasDecl(ScreenImpl, "deinitOwn")) ScreenImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "Screen")) {
            if (comptime @hasDecl(impls.Screen, "installHooks")) impls.Screen.installHooks();
        }
    }

    pub fn get_availWidth(instance: *runtime.Instance) anyerror!i32 {
        if (comptime !implemented.get_availWidth) @compileError("ScreenImpl declares no get_availWidth: Screen.availWidth is not implemented");
        return try ScreenImpl.get_availWidth(instance);
    }

    pub fn get_availHeight(instance: *runtime.Instance) anyerror!i32 {
        if (comptime !implemented.get_availHeight) @compileError("ScreenImpl declares no get_availHeight: Screen.availHeight is not implemented");
        return try ScreenImpl.get_availHeight(instance);
    }

    pub fn get_width(instance: *runtime.Instance) anyerror!i32 {
        if (comptime !implemented.get_width) @compileError("ScreenImpl declares no get_width: Screen.width is not implemented");
        return try ScreenImpl.get_width(instance);
    }

    pub fn get_height(instance: *runtime.Instance) anyerror!i32 {
        if (comptime !implemented.get_height) @compileError("ScreenImpl declares no get_height: Screen.height is not implemented");
        return try ScreenImpl.get_height(instance);
    }

    pub fn get_colorDepth(instance: *runtime.Instance) anyerror!u32 {
        if (comptime !implemented.get_colorDepth) @compileError("ScreenImpl declares no get_colorDepth: Screen.colorDepth is not implemented");
        return try ScreenImpl.get_colorDepth(instance);
    }

    pub fn get_pixelDepth(instance: *runtime.Instance) anyerror!u32 {
        if (comptime !implemented.get_pixelDepth) @compileError("ScreenImpl declares no get_pixelDepth: Screen.pixelDepth is not implemented");
        return try ScreenImpl.get_pixelDepth(instance);
    }

    /// Extended attributes: [SameObject]
    pub fn get_orientation(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_orientation) @compileError("ScreenImpl declares no get_orientation: Screen.orientation is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_orientation) |cached| {
            return cached;
        }
        const value = try ScreenImpl.get_orientation(instance);
        try @import("dom").same_object_cache.made(instance, value, "orientation", .per_miss);
        state.own.cached_orientation = value;
        return value;
    }

    /// Extended attributes: [SecureContext]
    pub fn get_isExtended(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_isExtended) @compileError("ScreenImpl declares no get_isExtended: Screen.isExtended is not implemented");
        return try ScreenImpl.get_isExtended(instance);
    }

    const event_handlers = @import("dom").event_handlers;

    /// Extended attributes: [SecureContext]
    pub fn get_onchange(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(ScreenImpl, "get_onchange")) @compileError("ScreenImpl.get_onchange was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "onchange");
    }

    /// Extended attributes: [SecureContext]
    pub fn set_onchange(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(ScreenImpl, "set_onchange")) @compileError("ScreenImpl.set_onchange was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "onchange", value);
    }

    /// Nullable callback attributes with [LegacyTreatNonObjectAsNull].
    pub const legacy_treat_non_object_as_null = .{"set_onchange"};

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_availWidth = @hasDecl(ScreenImpl, "get_availWidth"),
        .get_availHeight = @hasDecl(ScreenImpl, "get_availHeight"),
        .get_width = @hasDecl(ScreenImpl, "get_width"),
        .get_height = @hasDecl(ScreenImpl, "get_height"),
        .get_colorDepth = @hasDecl(ScreenImpl, "get_colorDepth"),
        .get_pixelDepth = @hasDecl(ScreenImpl, "get_pixelDepth"),
        .get_orientation = @hasDecl(ScreenImpl, "get_orientation"),
        .get_isExtended = @hasDecl(ScreenImpl, "get_isExtended"),
        .get_onchange = true,
        .set_onchange = true,
    };
};
