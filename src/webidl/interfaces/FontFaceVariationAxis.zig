//! Generated from: css-font-loading.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const FontFaceVariationAxisImpl = @import("impls").FontFaceVariationAxis;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const DOMString = @import("typedefs").DOMString;

pub const FontFaceVariationAxis = struct {
    pub const Meta = struct {
        pub const name = "FontFaceVariationAxis";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier_list = &.{ "Window", "Worker" } } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{
            .Window = true,
            .Worker = true,
        };

        /// Globals with no interface object for this interface (golden rule 2:
        /// src/webidl/codegen/interface_object_removals.zig); "*" is every global.
        pub const no_interface_object_in = .{"*"};

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("FontFaceVariationAxis", implemented, .{
            .{ "name", "get_name", null },
            .{ "axisTag", "get_axisTag", null },
            .{ "minimumValue", "get_minimumValue", null },
            .{ "maximumValue", "get_maximumValue", null },
            .{ "defaultValue", "get_defaultValue", null },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Methods defined/overridden by this interface
        pub const own_methods = .{};

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("FontFaceVariationAxis", implemented, .{
            .{ "name", "get_name", null },
            .{ "axisTag", "get_axisTag", null },
            .{ "minimumValue", "get_minimumValue", null },
            .{ "maximumValue", "get_maximumValue", null },
            .{ "defaultValue", "get_defaultValue", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("FontFaceVariationAxis", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*FontFaceVariationAxisImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_axisTag = if (implemented.get_axisTag) &get_axisTag else null,
        .get_defaultValue = if (implemented.get_defaultValue) &get_defaultValue else null,
        .get_maximumValue = if (implemented.get_maximumValue) &get_maximumValue else null,
        .get_minimumValue = if (implemented.get_minimumValue) &get_minimumValue else null,
        .get_name = if (implemented.get_name) &get_name else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("FontFaceVariationAxis has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(FontFaceVariationAxisImpl, "init") and @hasDecl(FontFaceVariationAxisImpl, "initOwn")) @compileError("FontFaceVariationAxisImpl defines both init and initOwn");
        if (comptime @hasDecl(FontFaceVariationAxisImpl, "init")) return FontFaceVariationAxisImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(FontFaceVariationAxisImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try FontFaceVariationAxisImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(FontFaceVariationAxisImpl, "init")) return false;
        if (comptime @hasDecl(FontFaceVariationAxisImpl, "construction_args")) {
            inline for (FontFaceVariationAxisImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(FontFaceVariationAxisImpl, "deinit") and @hasDecl(FontFaceVariationAxisImpl, "deinitOwn")) @compileError("FontFaceVariationAxisImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(FontFaceVariationAxisImpl, "deinit")) return FontFaceVariationAxisImpl.deinit(instance);
        if (comptime @hasDecl(FontFaceVariationAxisImpl, "deinitOwn")) FontFaceVariationAxisImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "FontFaceVariationAxis")) {
            if (comptime @hasDecl(impls.FontFaceVariationAxis, "installHooks")) impls.FontFaceVariationAxis.installHooks();
        }
    }

    pub fn get_name(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_name) @compileError("FontFaceVariationAxisImpl declares no get_name: FontFaceVariationAxis.name is not implemented");
        return try FontFaceVariationAxisImpl.get_name(instance);
    }

    pub fn get_axisTag(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_axisTag) @compileError("FontFaceVariationAxisImpl declares no get_axisTag: FontFaceVariationAxis.axisTag is not implemented");
        return try FontFaceVariationAxisImpl.get_axisTag(instance);
    }

    pub fn get_minimumValue(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_minimumValue) @compileError("FontFaceVariationAxisImpl declares no get_minimumValue: FontFaceVariationAxis.minimumValue is not implemented");
        return try FontFaceVariationAxisImpl.get_minimumValue(instance);
    }

    pub fn get_maximumValue(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_maximumValue) @compileError("FontFaceVariationAxisImpl declares no get_maximumValue: FontFaceVariationAxis.maximumValue is not implemented");
        return try FontFaceVariationAxisImpl.get_maximumValue(instance);
    }

    pub fn get_defaultValue(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_defaultValue) @compileError("FontFaceVariationAxisImpl declares no get_defaultValue: FontFaceVariationAxis.defaultValue is not implemented");
        return try FontFaceVariationAxisImpl.get_defaultValue(instance);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_name = false, // FontFaceVariationAxisImpl.get_name is a NotImplemented stub
        .get_axisTag = false, // FontFaceVariationAxisImpl.get_axisTag is a NotImplemented stub
        .get_minimumValue = false, // FontFaceVariationAxisImpl.get_minimumValue is a NotImplemented stub
        .get_maximumValue = false, // FontFaceVariationAxisImpl.get_maximumValue is a NotImplemented stub
        .get_defaultValue = false, // FontFaceVariationAxisImpl.get_defaultValue is a NotImplemented stub
    };
};
