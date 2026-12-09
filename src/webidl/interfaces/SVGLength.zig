//! Generated from: SVG.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const SVGLengthImpl = @import("impls").SVGLength;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const DOMString = @import("typedefs").DOMString;

pub const SVGLength = struct {
    pub const Meta = struct {
        pub const name = "SVGLength";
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
        pub const properties = webidl.exposure.attributes("SVGLength", implemented, .{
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
            .{ "SVG_LENGTHTYPE_UNKNOWN", "get_SVG_LENGTHTYPE_UNKNOWN" },
            .{ "SVG_LENGTHTYPE_NUMBER", "get_SVG_LENGTHTYPE_NUMBER" },
            .{ "SVG_LENGTHTYPE_PERCENTAGE", "get_SVG_LENGTHTYPE_PERCENTAGE" },
            .{ "SVG_LENGTHTYPE_EMS", "get_SVG_LENGTHTYPE_EMS" },
            .{ "SVG_LENGTHTYPE_EXS", "get_SVG_LENGTHTYPE_EXS" },
            .{ "SVG_LENGTHTYPE_PX", "get_SVG_LENGTHTYPE_PX" },
            .{ "SVG_LENGTHTYPE_CM", "get_SVG_LENGTHTYPE_CM" },
            .{ "SVG_LENGTHTYPE_MM", "get_SVG_LENGTHTYPE_MM" },
            .{ "SVG_LENGTHTYPE_IN", "get_SVG_LENGTHTYPE_IN" },
            .{ "SVG_LENGTHTYPE_PT", "get_SVG_LENGTHTYPE_PT" },
            .{ "SVG_LENGTHTYPE_PC", "get_SVG_LENGTHTYPE_PC" },
        };

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "newValueSpecifiedUnits",
            "convertToSpecifiedUnits",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("SVGLength", implemented, .{
            .{ "unitType", "get_unitType", null },
            .{ "value", "get_value", "set_value" },
            .{ "valueInSpecifiedUnits", "get_valueInSpecifiedUnits", "set_valueInSpecifiedUnits" },
            .{ "valueAsString", "get_valueAsString", "set_valueAsString" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("SVGLength", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*SVGLengthImpl.InternalState = null,
        },
    );

    // ========================================
    // Constants (static getters)
    // ========================================

    /// WebIDL constant: const unsigned short SVG_LENGTHTYPE_UNKNOWN = 0;
    pub fn get_SVG_LENGTHTYPE_UNKNOWN() u16 {
        return 0;
    }

    /// WebIDL constant: const unsigned short SVG_LENGTHTYPE_NUMBER = 1;
    pub fn get_SVG_LENGTHTYPE_NUMBER() u16 {
        return 1;
    }

    /// WebIDL constant: const unsigned short SVG_LENGTHTYPE_PERCENTAGE = 2;
    pub fn get_SVG_LENGTHTYPE_PERCENTAGE() u16 {
        return 2;
    }

    /// WebIDL constant: const unsigned short SVG_LENGTHTYPE_EMS = 3;
    pub fn get_SVG_LENGTHTYPE_EMS() u16 {
        return 3;
    }

    /// WebIDL constant: const unsigned short SVG_LENGTHTYPE_EXS = 4;
    pub fn get_SVG_LENGTHTYPE_EXS() u16 {
        return 4;
    }

    /// WebIDL constant: const unsigned short SVG_LENGTHTYPE_PX = 5;
    pub fn get_SVG_LENGTHTYPE_PX() u16 {
        return 5;
    }

    /// WebIDL constant: const unsigned short SVG_LENGTHTYPE_CM = 6;
    pub fn get_SVG_LENGTHTYPE_CM() u16 {
        return 6;
    }

    /// WebIDL constant: const unsigned short SVG_LENGTHTYPE_MM = 7;
    pub fn get_SVG_LENGTHTYPE_MM() u16 {
        return 7;
    }

    /// WebIDL constant: const unsigned short SVG_LENGTHTYPE_IN = 8;
    pub fn get_SVG_LENGTHTYPE_IN() u16 {
        return 8;
    }

    /// WebIDL constant: const unsigned short SVG_LENGTHTYPE_PT = 9;
    pub fn get_SVG_LENGTHTYPE_PT() u16 {
        return 9;
    }

    /// WebIDL constant: const unsigned short SVG_LENGTHTYPE_PC = 10;
    pub fn get_SVG_LENGTHTYPE_PC() u16 {
        return 10;
    }

    const delegates = .{
        .get_SVG_LENGTHTYPE_CM = &get_SVG_LENGTHTYPE_CM,
        .get_SVG_LENGTHTYPE_EMS = &get_SVG_LENGTHTYPE_EMS,
        .get_SVG_LENGTHTYPE_EXS = &get_SVG_LENGTHTYPE_EXS,
        .get_SVG_LENGTHTYPE_IN = &get_SVG_LENGTHTYPE_IN,
        .get_SVG_LENGTHTYPE_MM = &get_SVG_LENGTHTYPE_MM,
        .get_SVG_LENGTHTYPE_NUMBER = &get_SVG_LENGTHTYPE_NUMBER,
        .get_SVG_LENGTHTYPE_PC = &get_SVG_LENGTHTYPE_PC,
        .get_SVG_LENGTHTYPE_PERCENTAGE = &get_SVG_LENGTHTYPE_PERCENTAGE,
        .get_SVG_LENGTHTYPE_PT = &get_SVG_LENGTHTYPE_PT,
        .get_SVG_LENGTHTYPE_PX = &get_SVG_LENGTHTYPE_PX,
        .get_SVG_LENGTHTYPE_UNKNOWN = &get_SVG_LENGTHTYPE_UNKNOWN,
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
            if (comptime !takesConstructionArg(field_name)) @compileError("SVGLength has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(SVGLengthImpl, "init") and @hasDecl(SVGLengthImpl, "initOwn")) @compileError("SVGLengthImpl defines both init and initOwn");
        if (comptime @hasDecl(SVGLengthImpl, "init")) return SVGLengthImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(SVGLengthImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try SVGLengthImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(SVGLengthImpl, "init")) return false;
        if (comptime @hasDecl(SVGLengthImpl, "construction_args")) {
            inline for (SVGLengthImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(SVGLengthImpl, "deinit") and @hasDecl(SVGLengthImpl, "deinitOwn")) @compileError("SVGLengthImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(SVGLengthImpl, "deinit")) return SVGLengthImpl.deinit(instance);
        if (comptime @hasDecl(SVGLengthImpl, "deinitOwn")) SVGLengthImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "SVGLength")) {
            if (comptime @hasDecl(impls.SVGLength, "installHooks")) impls.SVGLength.installHooks();
        }
    }

    pub fn get_unitType(instance: *runtime.Instance) anyerror!u16 {
        if (comptime !implemented.get_unitType) @compileError("SVGLengthImpl declares no get_unitType: SVGLength.unitType is not implemented");
        return try SVGLengthImpl.get_unitType(instance);
    }

    pub fn get_value(instance: *runtime.Instance) anyerror!f32 {
        if (comptime !implemented.get_value) @compileError("SVGLengthImpl declares no get_value: SVGLength.value is not implemented");
        return try SVGLengthImpl.get_value(instance);
    }

    pub fn set_value(instance: *runtime.Instance, value: f32) anyerror!void {
        if (comptime !implemented.set_value) @compileError("SVGLengthImpl declares no set_value: SVGLength.value is not implemented");
        try SVGLengthImpl.set_value(instance, value);
    }

    pub fn get_valueInSpecifiedUnits(instance: *runtime.Instance) anyerror!f32 {
        if (comptime !implemented.get_valueInSpecifiedUnits) @compileError("SVGLengthImpl declares no get_valueInSpecifiedUnits: SVGLength.valueInSpecifiedUnits is not implemented");
        return try SVGLengthImpl.get_valueInSpecifiedUnits(instance);
    }

    pub fn set_valueInSpecifiedUnits(instance: *runtime.Instance, value: f32) anyerror!void {
        if (comptime !implemented.set_valueInSpecifiedUnits) @compileError("SVGLengthImpl declares no set_valueInSpecifiedUnits: SVGLength.valueInSpecifiedUnits is not implemented");
        try SVGLengthImpl.set_valueInSpecifiedUnits(instance, value);
    }

    pub fn get_valueAsString(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_valueAsString) @compileError("SVGLengthImpl declares no get_valueAsString: SVGLength.valueAsString is not implemented");
        return try SVGLengthImpl.get_valueAsString(instance);
    }

    pub fn set_valueAsString(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_valueAsString) @compileError("SVGLengthImpl declares no set_valueAsString: SVGLength.valueAsString is not implemented");
        try SVGLengthImpl.set_valueAsString(instance, value);
    }

    pub fn call_newValueSpecifiedUnits(instance: *runtime.Instance, unitType: u16, valueInSpecifiedUnits: f32) anyerror!void {
        if (comptime !implemented.call_newValueSpecifiedUnits) @compileError("SVGLengthImpl declares no call_newValueSpecifiedUnits: SVGLength.newValueSpecifiedUnits is not implemented");

        return try SVGLengthImpl.call_newValueSpecifiedUnits(instance, unitType, valueInSpecifiedUnits);
    }

    pub fn call_convertToSpecifiedUnits(instance: *runtime.Instance, unitType: u16) anyerror!void {
        if (comptime !implemented.call_convertToSpecifiedUnits) @compileError("SVGLengthImpl declares no call_convertToSpecifiedUnits: SVGLength.convertToSpecifiedUnits is not implemented");

        return try SVGLengthImpl.call_convertToSpecifiedUnits(instance, unitType);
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
        .get_unitType = @hasDecl(SVGLengthImpl, "get_unitType"),
        .get_value = @hasDecl(SVGLengthImpl, "get_value"),
        .set_value = @hasDecl(SVGLengthImpl, "set_value"),
        .get_valueInSpecifiedUnits = @hasDecl(SVGLengthImpl, "get_valueInSpecifiedUnits"),
        .set_valueInSpecifiedUnits = @hasDecl(SVGLengthImpl, "set_valueInSpecifiedUnits"),
        .get_valueAsString = @hasDecl(SVGLengthImpl, "get_valueAsString"),
        .set_valueAsString = @hasDecl(SVGLengthImpl, "set_valueAsString"),
        .call_newValueSpecifiedUnits = @hasDecl(SVGLengthImpl, "call_newValueSpecifiedUnits"),
        .call_convertToSpecifiedUnits = @hasDecl(SVGLengthImpl, "call_convertToSpecifiedUnits"),
    };
};
