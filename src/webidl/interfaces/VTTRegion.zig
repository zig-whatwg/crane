//! Generated from: webvtt.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const VTTRegionImpl = @import("impls").VTTRegion;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const ScrollSetting = @import("enums").ScrollSetting;
const DOMString = @import("typedefs").DOMString;

pub const VTTRegion = struct {
    pub const Meta = struct {
        pub const name = "VTTRegion";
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
        pub const properties = webidl.exposure.attributes("VTTRegion", implemented, .{
            .{ "id", "get_id", "set_id" },
            .{ "width", "get_width", "set_width" },
            .{ "lines", "get_lines", "set_lines" },
            .{ "regionAnchorX", "get_regionAnchorX", "set_regionAnchorX" },
            .{ "regionAnchorY", "get_regionAnchorY", "set_regionAnchorY" },
            .{ "viewportAnchorX", "get_viewportAnchorX", "set_viewportAnchorX" },
            .{ "viewportAnchorY", "get_viewportAnchorY", "set_viewportAnchorY" },
            .{ "scroll", "get_scroll", "set_scroll" },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Methods defined/overridden by this interface
        pub const own_methods = .{};

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("VTTRegion", implemented, .{
            .{ "id", "get_id", "set_id" },
            .{ "width", "get_width", "set_width" },
            .{ "lines", "get_lines", "set_lines" },
            .{ "regionAnchorX", "get_regionAnchorX", "set_regionAnchorX" },
            .{ "regionAnchorY", "get_regionAnchorY", "set_regionAnchorY" },
            .{ "viewportAnchorX", "get_viewportAnchorX", "set_viewportAnchorX" },
            .{ "viewportAnchorY", "get_viewportAnchorY", "set_viewportAnchorY" },
            .{ "scroll", "get_scroll", "set_scroll" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("VTTRegion", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*VTTRegionImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_id = if (implemented.get_id) &get_id else null,
        .get_lines = if (implemented.get_lines) &get_lines else null,
        .get_regionAnchorX = if (implemented.get_regionAnchorX) &get_regionAnchorX else null,
        .get_regionAnchorY = if (implemented.get_regionAnchorY) &get_regionAnchorY else null,
        .get_scroll = if (implemented.get_scroll) &get_scroll else null,
        .get_viewportAnchorX = if (implemented.get_viewportAnchorX) &get_viewportAnchorX else null,
        .get_viewportAnchorY = if (implemented.get_viewportAnchorY) &get_viewportAnchorY else null,
        .get_width = if (implemented.get_width) &get_width else null,

        .set_id = if (implemented.set_id) &set_id else null,
        .set_lines = if (implemented.set_lines) &set_lines else null,
        .set_regionAnchorX = if (implemented.set_regionAnchorX) &set_regionAnchorX else null,
        .set_regionAnchorY = if (implemented.set_regionAnchorY) &set_regionAnchorY else null,
        .set_scroll = if (implemented.set_scroll) &set_scroll else null,
        .set_viewportAnchorX = if (implemented.set_viewportAnchorX) &set_viewportAnchorX else null,
        .set_viewportAnchorY = if (implemented.set_viewportAnchorY) &set_viewportAnchorY else null,
        .set_width = if (implemented.set_width) &set_width else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("VTTRegion has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(VTTRegionImpl, "init") and @hasDecl(VTTRegionImpl, "initOwn")) @compileError("VTTRegionImpl defines both init and initOwn");
        if (comptime @hasDecl(VTTRegionImpl, "init")) return VTTRegionImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(VTTRegionImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try VTTRegionImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(VTTRegionImpl, "init")) return false;
        if (comptime @hasDecl(VTTRegionImpl, "construction_args")) {
            inline for (VTTRegionImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(VTTRegionImpl, "deinit") and @hasDecl(VTTRegionImpl, "deinitOwn")) @compileError("VTTRegionImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(VTTRegionImpl, "deinit")) return VTTRegionImpl.deinit(instance);
        if (comptime @hasDecl(VTTRegionImpl, "deinitOwn")) VTTRegionImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "VTTRegion")) {
            if (comptime @hasDecl(impls.VTTRegion, "installHooks")) impls.VTTRegion.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 0;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("VTTRegionImpl declares no call_constructor: VTTRegion's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(VTTRegionImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try VTTRegionImpl.call_constructor(instance);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try VTTRegionImpl.call_constructor(ctx);
        }
    }

    pub fn get_id(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_id) @compileError("VTTRegionImpl declares no get_id: VTTRegion.id is not implemented");
        return try VTTRegionImpl.get_id(instance);
    }

    pub fn set_id(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_id) @compileError("VTTRegionImpl declares no set_id: VTTRegion.id is not implemented");
        try VTTRegionImpl.set_id(instance, value);
    }

    pub fn get_width(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_width) @compileError("VTTRegionImpl declares no get_width: VTTRegion.width is not implemented");
        return try VTTRegionImpl.get_width(instance);
    }

    pub fn set_width(instance: *runtime.Instance, value: f64) anyerror!void {
        if (comptime !implemented.set_width) @compileError("VTTRegionImpl declares no set_width: VTTRegion.width is not implemented");
        try VTTRegionImpl.set_width(instance, value);
    }

    pub fn get_lines(instance: *runtime.Instance) anyerror!u32 {
        if (comptime !implemented.get_lines) @compileError("VTTRegionImpl declares no get_lines: VTTRegion.lines is not implemented");
        return try VTTRegionImpl.get_lines(instance);
    }

    pub fn set_lines(instance: *runtime.Instance, value: u32) anyerror!void {
        if (comptime !implemented.set_lines) @compileError("VTTRegionImpl declares no set_lines: VTTRegion.lines is not implemented");
        try VTTRegionImpl.set_lines(instance, value);
    }

    pub fn get_regionAnchorX(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_regionAnchorX) @compileError("VTTRegionImpl declares no get_regionAnchorX: VTTRegion.regionAnchorX is not implemented");
        return try VTTRegionImpl.get_regionAnchorX(instance);
    }

    pub fn set_regionAnchorX(instance: *runtime.Instance, value: f64) anyerror!void {
        if (comptime !implemented.set_regionAnchorX) @compileError("VTTRegionImpl declares no set_regionAnchorX: VTTRegion.regionAnchorX is not implemented");
        try VTTRegionImpl.set_regionAnchorX(instance, value);
    }

    pub fn get_regionAnchorY(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_regionAnchorY) @compileError("VTTRegionImpl declares no get_regionAnchorY: VTTRegion.regionAnchorY is not implemented");
        return try VTTRegionImpl.get_regionAnchorY(instance);
    }

    pub fn set_regionAnchorY(instance: *runtime.Instance, value: f64) anyerror!void {
        if (comptime !implemented.set_regionAnchorY) @compileError("VTTRegionImpl declares no set_regionAnchorY: VTTRegion.regionAnchorY is not implemented");
        try VTTRegionImpl.set_regionAnchorY(instance, value);
    }

    pub fn get_viewportAnchorX(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_viewportAnchorX) @compileError("VTTRegionImpl declares no get_viewportAnchorX: VTTRegion.viewportAnchorX is not implemented");
        return try VTTRegionImpl.get_viewportAnchorX(instance);
    }

    pub fn set_viewportAnchorX(instance: *runtime.Instance, value: f64) anyerror!void {
        if (comptime !implemented.set_viewportAnchorX) @compileError("VTTRegionImpl declares no set_viewportAnchorX: VTTRegion.viewportAnchorX is not implemented");
        try VTTRegionImpl.set_viewportAnchorX(instance, value);
    }

    pub fn get_viewportAnchorY(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_viewportAnchorY) @compileError("VTTRegionImpl declares no get_viewportAnchorY: VTTRegion.viewportAnchorY is not implemented");
        return try VTTRegionImpl.get_viewportAnchorY(instance);
    }

    pub fn set_viewportAnchorY(instance: *runtime.Instance, value: f64) anyerror!void {
        if (comptime !implemented.set_viewportAnchorY) @compileError("VTTRegionImpl declares no set_viewportAnchorY: VTTRegion.viewportAnchorY is not implemented");
        try VTTRegionImpl.set_viewportAnchorY(instance, value);
    }

    pub fn get_scroll(instance: *runtime.Instance) anyerror!ScrollSetting {
        if (comptime !implemented.get_scroll) @compileError("VTTRegionImpl declares no get_scroll: VTTRegion.scroll is not implemented");
        return try VTTRegionImpl.get_scroll(instance);
    }

    pub fn set_scroll(instance: *runtime.Instance, value: ScrollSetting) anyerror!void {
        if (comptime !implemented.set_scroll) @compileError("VTTRegionImpl declares no set_scroll: VTTRegion.scroll is not implemented");
        try VTTRegionImpl.set_scroll(instance, value);
    }

    /// WebIDL `double` and `float` (not `unrestricted`): the values NaN and
    /// the infinities throw a TypeError for (bit i = argument i; an attribute
    /// setter's value is bit 0).
    pub const restricted_floats = .{
        .{ "set_width", 0b1 },
        .{ "set_regionAnchorX", 0b1 },
        .{ "set_regionAnchorY", 0b1 },
        .{ "set_viewportAnchorX", 0b1 },
        .{ "set_viewportAnchorY", 0b1 },
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_id = @hasDecl(VTTRegionImpl, "get_id"),
        .set_id = @hasDecl(VTTRegionImpl, "set_id"),
        .get_width = @hasDecl(VTTRegionImpl, "get_width"),
        .set_width = @hasDecl(VTTRegionImpl, "set_width"),
        .get_lines = @hasDecl(VTTRegionImpl, "get_lines"),
        .set_lines = @hasDecl(VTTRegionImpl, "set_lines"),
        .get_regionAnchorX = @hasDecl(VTTRegionImpl, "get_regionAnchorX"),
        .set_regionAnchorX = @hasDecl(VTTRegionImpl, "set_regionAnchorX"),
        .get_regionAnchorY = @hasDecl(VTTRegionImpl, "get_regionAnchorY"),
        .set_regionAnchorY = @hasDecl(VTTRegionImpl, "set_regionAnchorY"),
        .get_viewportAnchorX = @hasDecl(VTTRegionImpl, "get_viewportAnchorX"),
        .set_viewportAnchorX = @hasDecl(VTTRegionImpl, "set_viewportAnchorX"),
        .get_viewportAnchorY = @hasDecl(VTTRegionImpl, "get_viewportAnchorY"),
        .set_viewportAnchorY = @hasDecl(VTTRegionImpl, "set_viewportAnchorY"),
        .get_scroll = @hasDecl(VTTRegionImpl, "get_scroll"),
        .set_scroll = @hasDecl(VTTRegionImpl, "set_scroll"),
        .call_constructor = @hasDecl(VTTRegionImpl, "call_constructor"),
    };
};
