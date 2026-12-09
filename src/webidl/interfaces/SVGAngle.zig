//! Generated from: SVG.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const SVGAngleImpl = @import("impls").SVGAngle;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const DOMString = @import("typedefs").DOMString;

pub const SVGAngle = struct {
    pub const Meta = struct {
        pub const name = "SVGAngle";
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
        pub const properties = webidl.exposure.attributes("SVGAngle", implemented, .{
            .{ "unitType", "get_unitType", null },
            .{ "value", "get_value", "set_value" },
            .{ "valueInSpecifiedUnits", "get_valueInSpecifiedUnits", "set_valueInSpecifiedUnits" },
            .{ "valueAsString", "get_valueAsString", "set_valueAsString" },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "newValueSpecifiedUnits", "call_newValueSpecifiedUnits", 2 },
            .{ "convertToSpecifiedUnits", "call_convertToSpecifiedUnits", 1 },
        });

        /// Constants binding hints for V8Interface (JS name, getter fn name)
        pub const constants = .{
            .{ "SVG_ANGLETYPE_UNKNOWN", "get_SVG_ANGLETYPE_UNKNOWN" },
            .{ "SVG_ANGLETYPE_UNSPECIFIED", "get_SVG_ANGLETYPE_UNSPECIFIED" },
            .{ "SVG_ANGLETYPE_DEG", "get_SVG_ANGLETYPE_DEG" },
            .{ "SVG_ANGLETYPE_RAD", "get_SVG_ANGLETYPE_RAD" },
            .{ "SVG_ANGLETYPE_GRAD", "get_SVG_ANGLETYPE_GRAD" },
        };

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "newValueSpecifiedUnits",
            "convertToSpecifiedUnits",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("SVGAngle", implemented, .{
            .{ "unitType", "get_unitType", null },
            .{ "value", "get_value", "set_value" },
            .{ "valueInSpecifiedUnits", "get_valueInSpecifiedUnits", "set_valueInSpecifiedUnits" },
            .{ "valueAsString", "get_valueAsString", "set_valueAsString" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("SVGAngle", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*SVGAngleImpl.InternalState = null,
        },
    );

    // ========================================
    // Constants (static getters)
    // ========================================

    /// WebIDL constant: const unsigned short SVG_ANGLETYPE_UNKNOWN = 0;
    pub fn get_SVG_ANGLETYPE_UNKNOWN() u16 {
        return 0;
    }

    /// WebIDL constant: const unsigned short SVG_ANGLETYPE_UNSPECIFIED = 1;
    pub fn get_SVG_ANGLETYPE_UNSPECIFIED() u16 {
        return 1;
    }

    /// WebIDL constant: const unsigned short SVG_ANGLETYPE_DEG = 2;
    pub fn get_SVG_ANGLETYPE_DEG() u16 {
        return 2;
    }

    /// WebIDL constant: const unsigned short SVG_ANGLETYPE_RAD = 3;
    pub fn get_SVG_ANGLETYPE_RAD() u16 {
        return 3;
    }

    /// WebIDL constant: const unsigned short SVG_ANGLETYPE_GRAD = 4;
    pub fn get_SVG_ANGLETYPE_GRAD() u16 {
        return 4;
    }

    const delegates = .{
        .get_SVG_ANGLETYPE_DEG = &get_SVG_ANGLETYPE_DEG,
        .get_SVG_ANGLETYPE_GRAD = &get_SVG_ANGLETYPE_GRAD,
        .get_SVG_ANGLETYPE_RAD = &get_SVG_ANGLETYPE_RAD,
        .get_SVG_ANGLETYPE_UNKNOWN = &get_SVG_ANGLETYPE_UNKNOWN,
        .get_SVG_ANGLETYPE_UNSPECIFIED = &get_SVG_ANGLETYPE_UNSPECIFIED,
        .get_unitType = if (implemented.get_unitType) &get_unitType else null,
        .get_value = if (implemented.get_value) &get_value else null,
        .get_valueAsString = if (implemented.get_valueAsString) &get_valueAsString else null,
        .get_valueInSpecifiedUnits = if (implemented.get_valueInSpecifiedUnits) &get_valueInSpecifiedUnits else null,

        .set_value = if (implemented.set_value) &set_value else null,
        .set_valueAsString = if (implemented.set_valueAsString) &set_valueAsString else null,
        .set_valueInSpecifiedUnits = if (implemented.set_valueInSpecifiedUnits) &set_valueInSpecifiedUnits else null,

        .call_convertToSpecifiedUnits = if (implemented.call_convertToSpecifiedUnits) &call_convertToSpecifiedUnits else null,
        .call_newValueSpecifiedUnits = if (implemented.call_newValueSpecifiedUnits) &call_newValueSpecifiedUnits else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("SVGAngle has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(SVGAngleImpl, "init") and @hasDecl(SVGAngleImpl, "initOwn")) @compileError("SVGAngleImpl defines both init and initOwn");
        if (comptime @hasDecl(SVGAngleImpl, "init")) return SVGAngleImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(SVGAngleImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try SVGAngleImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(SVGAngleImpl, "init")) return false;
        if (comptime @hasDecl(SVGAngleImpl, "construction_args")) {
            inline for (SVGAngleImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(SVGAngleImpl, "deinit") and @hasDecl(SVGAngleImpl, "deinitOwn")) @compileError("SVGAngleImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(SVGAngleImpl, "deinit")) return SVGAngleImpl.deinit(instance);
        if (comptime @hasDecl(SVGAngleImpl, "deinitOwn")) SVGAngleImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "SVGAngle")) {
            if (comptime @hasDecl(impls.SVGAngle, "installHooks")) impls.SVGAngle.installHooks();
        }
    }

    pub fn get_unitType(instance: *runtime.Instance) anyerror!u16 {
        if (comptime !implemented.get_unitType) @compileError("SVGAngleImpl declares no get_unitType: SVGAngle.unitType is not implemented");
        return try SVGAngleImpl.get_unitType(instance);
    }

    pub fn get_value(instance: *runtime.Instance) anyerror!f32 {
        if (comptime !implemented.get_value) @compileError("SVGAngleImpl declares no get_value: SVGAngle.value is not implemented");
        return try SVGAngleImpl.get_value(instance);
    }

    pub fn set_value(instance: *runtime.Instance, value: f32) anyerror!void {
        if (comptime !implemented.set_value) @compileError("SVGAngleImpl declares no set_value: SVGAngle.value is not implemented");
        try SVGAngleImpl.set_value(instance, value);
    }

    pub fn get_valueInSpecifiedUnits(instance: *runtime.Instance) anyerror!f32 {
        if (comptime !implemented.get_valueInSpecifiedUnits) @compileError("SVGAngleImpl declares no get_valueInSpecifiedUnits: SVGAngle.valueInSpecifiedUnits is not implemented");
        return try SVGAngleImpl.get_valueInSpecifiedUnits(instance);
    }

    pub fn set_valueInSpecifiedUnits(instance: *runtime.Instance, value: f32) anyerror!void {
        if (comptime !implemented.set_valueInSpecifiedUnits) @compileError("SVGAngleImpl declares no set_valueInSpecifiedUnits: SVGAngle.valueInSpecifiedUnits is not implemented");
        try SVGAngleImpl.set_valueInSpecifiedUnits(instance, value);
    }

    pub fn get_valueAsString(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_valueAsString) @compileError("SVGAngleImpl declares no get_valueAsString: SVGAngle.valueAsString is not implemented");
        return try SVGAngleImpl.get_valueAsString(instance);
    }

    pub fn set_valueAsString(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_valueAsString) @compileError("SVGAngleImpl declares no set_valueAsString: SVGAngle.valueAsString is not implemented");
        try SVGAngleImpl.set_valueAsString(instance, value);
    }

    pub fn call_newValueSpecifiedUnits(instance: *runtime.Instance, unitType: u16, valueInSpecifiedUnits: f32) anyerror!void {
        if (comptime !implemented.call_newValueSpecifiedUnits) @compileError("SVGAngleImpl declares no call_newValueSpecifiedUnits: SVGAngle.newValueSpecifiedUnits is not implemented");

        return try SVGAngleImpl.call_newValueSpecifiedUnits(instance, unitType, valueInSpecifiedUnits);
    }

    pub fn call_convertToSpecifiedUnits(instance: *runtime.Instance, unitType: u16) anyerror!void {
        if (comptime !implemented.call_convertToSpecifiedUnits) @compileError("SVGAngleImpl declares no call_convertToSpecifiedUnits: SVGAngle.convertToSpecifiedUnits is not implemented");

        return try SVGAngleImpl.call_convertToSpecifiedUnits(instance, unitType);
    }

    /// WebIDL `double` and `float` (not `unrestricted`): the values NaN and
    /// the infinities throw a TypeError for (bit i = argument i; an attribute
    /// setter's value is bit 0).
    pub const restricted_floats = .{
        .{ "set_value", 0b1 },
        .{ "set_valueInSpecifiedUnits", 0b1 },
        .{ "call_newValueSpecifiedUnits", 0b10 },
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_unitType = @hasDecl(SVGAngleImpl, "get_unitType"),
        .get_value = @hasDecl(SVGAngleImpl, "get_value"),
        .set_value = @hasDecl(SVGAngleImpl, "set_value"),
        .get_valueInSpecifiedUnits = @hasDecl(SVGAngleImpl, "get_valueInSpecifiedUnits"),
        .set_valueInSpecifiedUnits = @hasDecl(SVGAngleImpl, "set_valueInSpecifiedUnits"),
        .get_valueAsString = @hasDecl(SVGAngleImpl, "get_valueAsString"),
        .set_valueAsString = @hasDecl(SVGAngleImpl, "set_valueAsString"),
        .call_newValueSpecifiedUnits = @hasDecl(SVGAngleImpl, "call_newValueSpecifiedUnits"),
        .call_convertToSpecifiedUnits = @hasDecl(SVGAngleImpl, "call_convertToSpecifiedUnits"),
    };
};
