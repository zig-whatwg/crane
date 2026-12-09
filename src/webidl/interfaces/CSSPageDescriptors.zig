//! Generated from: cssom.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const CSSPageDescriptorsImpl = @import("impls").CSSPageDescriptors;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const CSSStyleDeclaration = @import("interfaces").CSSStyleDeclaration;
const CSSOMString = @import("typedefs").CSSOMString;
const CSSRule = @import("interfaces").CSSRule;

pub const CSSPageDescriptors = struct {
    pub const Meta = struct {
        pub const name = "CSSPageDescriptors";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = CSSStyleDeclaration.State;
        pub const ParentInterface = CSSStyleDeclaration;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("CSSPageDescriptors", implemented, .{
            .{ "margin", "get_margin", "set_margin" },
            .{ "marginTop", "get_marginTop", "set_marginTop" },
            .{ "marginRight", "get_marginRight", "set_marginRight" },
            .{ "marginBottom", "get_marginBottom", "set_marginBottom" },
            .{ "marginLeft", "get_marginLeft", "set_marginLeft" },
            .{ "margin-top", "get_margin_top", "set_margin_top" },
            .{ "margin-right", "get_margin_right", "set_margin_right" },
            .{ "margin-bottom", "get_margin_bottom", "set_margin_bottom" },
            .{ "margin-left", "get_margin_left", "set_margin_left" },
            .{ "size", "get_size", "set_size" },
            .{ "pageOrientation", "get_pageOrientation", "set_pageOrientation" },
            .{ "page-orientation", "get_page_orientation", "set_page_orientation" },
            .{ "marks", "get_marks", "set_marks" },
            .{ "bleed", "get_bleed", "set_bleed" },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Methods defined/overridden by this interface
        pub const own_methods = .{};

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{
            "item",
            "getPropertyValue",
            "getPropertyPriority",
            "setProperty",
            "removeProperty",
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("CSSPageDescriptors", implemented, .{
            .{ "margin", "get_margin", "set_margin" },
            .{ "marginTop", "get_marginTop", "set_marginTop" },
            .{ "marginRight", "get_marginRight", "set_marginRight" },
            .{ "marginBottom", "get_marginBottom", "set_marginBottom" },
            .{ "marginLeft", "get_marginLeft", "set_marginLeft" },
            .{ "margin-top", "get_margin_top", "set_margin_top" },
            .{ "margin-right", "get_margin_right", "set_margin_right" },
            .{ "margin-bottom", "get_margin_bottom", "set_margin_bottom" },
            .{ "margin-left", "get_margin_left", "set_margin_left" },
            .{ "size", "get_size", "set_size" },
            .{ "pageOrientation", "get_pageOrientation", "set_pageOrientation" },
            .{ "page-orientation", "get_page_orientation", "set_page_orientation" },
            .{ "marks", "get_marks", "set_marks" },
            .{ "bleed", "get_bleed", "set_bleed" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("CSSPageDescriptors", implemented, .{});

        pub const has_constructor = false;

        /// WebIDL 2.5.6 special operations, own or inherited (the derived-most):
        /// the function that runs each. The binding installs indexed and named
        /// property handlers from this table (webidl.SpecialOperations).
        pub const special_operations: webidl.SpecialOperations = .{
            .indexed_getter = .{ .function = "call_item" },
            .named_getter = .{ .function = "call_namedItem" },
            .named_setter = .{ .function = "call_setNamedItem" },
            .crane_css_properties = true,
        };
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*CSSPageDescriptorsImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_bleed = if (implemented.get_bleed) &get_bleed else null,
        .get_margin = if (implemented.get_margin) &get_margin else null,
        .get_marginBottom = if (implemented.get_marginBottom) &get_marginBottom else null,
        .get_marginLeft = if (implemented.get_marginLeft) &get_marginLeft else null,
        .get_marginRight = if (implemented.get_marginRight) &get_marginRight else null,
        .get_marginTop = if (implemented.get_marginTop) &get_marginTop else null,
        .get_margin_bottom = if (implemented.get_margin_bottom) &get_margin_bottom else null,
        .get_margin_left = if (implemented.get_margin_left) &get_margin_left else null,
        .get_margin_right = if (implemented.get_margin_right) &get_margin_right else null,
        .get_margin_top = if (implemented.get_margin_top) &get_margin_top else null,
        .get_marks = if (implemented.get_marks) &get_marks else null,
        .get_pageOrientation = if (implemented.get_pageOrientation) &get_pageOrientation else null,
        .get_page_orientation = if (implemented.get_page_orientation) &get_page_orientation else null,
        .get_size = if (implemented.get_size) &get_size else null,

        .set_bleed = if (implemented.set_bleed) &set_bleed else null,
        .set_margin = if (implemented.set_margin) &set_margin else null,
        .set_marginBottom = if (implemented.set_marginBottom) &set_marginBottom else null,
        .set_marginLeft = if (implemented.set_marginLeft) &set_marginLeft else null,
        .set_marginRight = if (implemented.set_marginRight) &set_marginRight else null,
        .set_marginTop = if (implemented.set_marginTop) &set_marginTop else null,
        .set_margin_bottom = if (implemented.set_margin_bottom) &set_margin_bottom else null,
        .set_margin_left = if (implemented.set_margin_left) &set_margin_left else null,
        .set_margin_right = if (implemented.set_margin_right) &set_margin_right else null,
        .set_margin_top = if (implemented.set_margin_top) &set_margin_top else null,
        .set_marks = if (implemented.set_marks) &set_marks else null,
        .set_pageOrientation = if (implemented.set_pageOrientation) &set_pageOrientation else null,
        .set_page_orientation = if (implemented.set_page_orientation) &set_page_orientation else null,
        .set_size = if (implemented.set_size) &set_size else null,

        .call_namedItem = &call_namedItem,
        .call_setNamedItem = &call_setNamedItem,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("CSSPageDescriptors has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(CSSPageDescriptorsImpl, "init") and @hasDecl(CSSPageDescriptorsImpl, "initOwn")) @compileError("CSSPageDescriptorsImpl defines both init and initOwn");
        if (comptime @hasDecl(CSSPageDescriptorsImpl, "init")) return CSSPageDescriptorsImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(CSSPageDescriptorsImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try CSSPageDescriptorsImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(CSSPageDescriptorsImpl, "init")) return false;
        if (comptime @hasDecl(CSSPageDescriptorsImpl, "construction_args")) {
            inline for (CSSPageDescriptorsImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(CSSPageDescriptorsImpl, "deinit") and @hasDecl(CSSPageDescriptorsImpl, "deinitOwn")) @compileError("CSSPageDescriptorsImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(CSSPageDescriptorsImpl, "deinit")) return CSSPageDescriptorsImpl.deinit(instance);
        if (comptime @hasDecl(CSSPageDescriptorsImpl, "deinitOwn")) CSSPageDescriptorsImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "CSSPageDescriptors")) {
            if (comptime @hasDecl(impls.CSSPageDescriptors, "installHooks")) impls.CSSPageDescriptors.installHooks();
        }
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn get_margin(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_margin) @compileError("CSSPageDescriptorsImpl declares no get_margin: CSSPageDescriptors.margin is not implemented");
        return try CSSPageDescriptorsImpl.get_margin(instance);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn set_margin(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_margin) @compileError("CSSPageDescriptorsImpl declares no set_margin: CSSPageDescriptors.margin is not implemented");
        try CSSPageDescriptorsImpl.set_margin(instance, value);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn get_marginTop(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_marginTop) @compileError("CSSPageDescriptorsImpl declares no get_marginTop: CSSPageDescriptors.marginTop is not implemented");
        return try CSSPageDescriptorsImpl.get_marginTop(instance);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn set_marginTop(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_marginTop) @compileError("CSSPageDescriptorsImpl declares no set_marginTop: CSSPageDescriptors.marginTop is not implemented");
        try CSSPageDescriptorsImpl.set_marginTop(instance, value);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn get_marginRight(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_marginRight) @compileError("CSSPageDescriptorsImpl declares no get_marginRight: CSSPageDescriptors.marginRight is not implemented");
        return try CSSPageDescriptorsImpl.get_marginRight(instance);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn set_marginRight(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_marginRight) @compileError("CSSPageDescriptorsImpl declares no set_marginRight: CSSPageDescriptors.marginRight is not implemented");
        try CSSPageDescriptorsImpl.set_marginRight(instance, value);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn get_marginBottom(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_marginBottom) @compileError("CSSPageDescriptorsImpl declares no get_marginBottom: CSSPageDescriptors.marginBottom is not implemented");
        return try CSSPageDescriptorsImpl.get_marginBottom(instance);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn set_marginBottom(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_marginBottom) @compileError("CSSPageDescriptorsImpl declares no set_marginBottom: CSSPageDescriptors.marginBottom is not implemented");
        try CSSPageDescriptorsImpl.set_marginBottom(instance, value);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn get_marginLeft(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_marginLeft) @compileError("CSSPageDescriptorsImpl declares no get_marginLeft: CSSPageDescriptors.marginLeft is not implemented");
        return try CSSPageDescriptorsImpl.get_marginLeft(instance);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn set_marginLeft(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_marginLeft) @compileError("CSSPageDescriptorsImpl declares no set_marginLeft: CSSPageDescriptors.marginLeft is not implemented");
        try CSSPageDescriptorsImpl.set_marginLeft(instance, value);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn get_margin_top(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_margin_top) @compileError("CSSPageDescriptorsImpl declares no get_margin_top: CSSPageDescriptors.margin-top is not implemented");
        return try CSSPageDescriptorsImpl.get_margin_top(instance);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn set_margin_top(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_margin_top) @compileError("CSSPageDescriptorsImpl declares no set_margin_top: CSSPageDescriptors.margin-top is not implemented");
        try CSSPageDescriptorsImpl.set_margin_top(instance, value);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn get_margin_right(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_margin_right) @compileError("CSSPageDescriptorsImpl declares no get_margin_right: CSSPageDescriptors.margin-right is not implemented");
        return try CSSPageDescriptorsImpl.get_margin_right(instance);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn set_margin_right(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_margin_right) @compileError("CSSPageDescriptorsImpl declares no set_margin_right: CSSPageDescriptors.margin-right is not implemented");
        try CSSPageDescriptorsImpl.set_margin_right(instance, value);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn get_margin_bottom(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_margin_bottom) @compileError("CSSPageDescriptorsImpl declares no get_margin_bottom: CSSPageDescriptors.margin-bottom is not implemented");
        return try CSSPageDescriptorsImpl.get_margin_bottom(instance);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn set_margin_bottom(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_margin_bottom) @compileError("CSSPageDescriptorsImpl declares no set_margin_bottom: CSSPageDescriptors.margin-bottom is not implemented");
        try CSSPageDescriptorsImpl.set_margin_bottom(instance, value);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn get_margin_left(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_margin_left) @compileError("CSSPageDescriptorsImpl declares no get_margin_left: CSSPageDescriptors.margin-left is not implemented");
        return try CSSPageDescriptorsImpl.get_margin_left(instance);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn set_margin_left(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_margin_left) @compileError("CSSPageDescriptorsImpl declares no set_margin_left: CSSPageDescriptors.margin-left is not implemented");
        try CSSPageDescriptorsImpl.set_margin_left(instance, value);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn get_size(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_size) @compileError("CSSPageDescriptorsImpl declares no get_size: CSSPageDescriptors.size is not implemented");
        return try CSSPageDescriptorsImpl.get_size(instance);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn set_size(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_size) @compileError("CSSPageDescriptorsImpl declares no set_size: CSSPageDescriptors.size is not implemented");
        try CSSPageDescriptorsImpl.set_size(instance, value);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn get_pageOrientation(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_pageOrientation) @compileError("CSSPageDescriptorsImpl declares no get_pageOrientation: CSSPageDescriptors.pageOrientation is not implemented");
        return try CSSPageDescriptorsImpl.get_pageOrientation(instance);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn set_pageOrientation(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_pageOrientation) @compileError("CSSPageDescriptorsImpl declares no set_pageOrientation: CSSPageDescriptors.pageOrientation is not implemented");
        try CSSPageDescriptorsImpl.set_pageOrientation(instance, value);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn get_page_orientation(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_page_orientation) @compileError("CSSPageDescriptorsImpl declares no get_page_orientation: CSSPageDescriptors.page-orientation is not implemented");
        return try CSSPageDescriptorsImpl.get_page_orientation(instance);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn set_page_orientation(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_page_orientation) @compileError("CSSPageDescriptorsImpl declares no set_page_orientation: CSSPageDescriptors.page-orientation is not implemented");
        try CSSPageDescriptorsImpl.set_page_orientation(instance, value);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn get_marks(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_marks) @compileError("CSSPageDescriptorsImpl declares no get_marks: CSSPageDescriptors.marks is not implemented");
        return try CSSPageDescriptorsImpl.get_marks(instance);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn set_marks(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_marks) @compileError("CSSPageDescriptorsImpl declares no set_marks: CSSPageDescriptors.marks is not implemented");
        try CSSPageDescriptorsImpl.set_marks(instance, value);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn get_bleed(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_bleed) @compileError("CSSPageDescriptorsImpl declares no get_bleed: CSSPageDescriptors.bleed is not implemented");
        return try CSSPageDescriptorsImpl.get_bleed(instance);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn set_bleed(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_bleed) @compileError("CSSPageDescriptorsImpl declares no set_bleed: CSSPageDescriptors.bleed is not implemented");
        try CSSPageDescriptorsImpl.set_bleed(instance, value);
    }

    /// WebIDL [LegacyNullToEmptyString]: the values null converts to "" for
    /// (bit i = argument i; an attribute setter's value is bit 0).
    pub const legacy_null_to_empty = .{
        .{ "set_margin", 0b1 },
        .{ "set_marginTop", 0b1 },
        .{ "set_marginRight", 0b1 },
        .{ "set_marginBottom", 0b1 },
        .{ "set_marginLeft", 0b1 },
        .{ "set_margin_top", 0b1 },
        .{ "set_margin_right", 0b1 },
        .{ "set_margin_bottom", 0b1 },
        .{ "set_margin_left", 0b1 },
        .{ "set_size", 0b1 },
        .{ "set_pageOrientation", 0b1 },
        .{ "set_page_orientation", 0b1 },
        .{ "set_marks", 0b1 },
        .{ "set_bleed", 0b1 },
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_margin = @hasDecl(CSSPageDescriptorsImpl, "get_margin"),
        .set_margin = @hasDecl(CSSPageDescriptorsImpl, "set_margin"),
        .get_marginTop = @hasDecl(CSSPageDescriptorsImpl, "get_marginTop"),
        .set_marginTop = @hasDecl(CSSPageDescriptorsImpl, "set_marginTop"),
        .get_marginRight = @hasDecl(CSSPageDescriptorsImpl, "get_marginRight"),
        .set_marginRight = @hasDecl(CSSPageDescriptorsImpl, "set_marginRight"),
        .get_marginBottom = @hasDecl(CSSPageDescriptorsImpl, "get_marginBottom"),
        .set_marginBottom = @hasDecl(CSSPageDescriptorsImpl, "set_marginBottom"),
        .get_marginLeft = @hasDecl(CSSPageDescriptorsImpl, "get_marginLeft"),
        .set_marginLeft = @hasDecl(CSSPageDescriptorsImpl, "set_marginLeft"),
        .get_margin_top = @hasDecl(CSSPageDescriptorsImpl, "get_margin_top"),
        .set_margin_top = @hasDecl(CSSPageDescriptorsImpl, "set_margin_top"),
        .get_margin_right = @hasDecl(CSSPageDescriptorsImpl, "get_margin_right"),
        .set_margin_right = @hasDecl(CSSPageDescriptorsImpl, "set_margin_right"),
        .get_margin_bottom = @hasDecl(CSSPageDescriptorsImpl, "get_margin_bottom"),
        .set_margin_bottom = @hasDecl(CSSPageDescriptorsImpl, "set_margin_bottom"),
        .get_margin_left = @hasDecl(CSSPageDescriptorsImpl, "get_margin_left"),
        .set_margin_left = @hasDecl(CSSPageDescriptorsImpl, "set_margin_left"),
        .get_size = @hasDecl(CSSPageDescriptorsImpl, "get_size"),
        .set_size = @hasDecl(CSSPageDescriptorsImpl, "set_size"),
        .get_pageOrientation = @hasDecl(CSSPageDescriptorsImpl, "get_pageOrientation"),
        .set_pageOrientation = @hasDecl(CSSPageDescriptorsImpl, "set_pageOrientation"),
        .get_page_orientation = @hasDecl(CSSPageDescriptorsImpl, "get_page_orientation"),
        .set_page_orientation = @hasDecl(CSSPageDescriptorsImpl, "set_page_orientation"),
        .get_marks = @hasDecl(CSSPageDescriptorsImpl, "get_marks"),
        .set_marks = @hasDecl(CSSPageDescriptorsImpl, "set_marks"),
        .get_bleed = @hasDecl(CSSPageDescriptorsImpl, "get_bleed"),
        .set_bleed = @hasDecl(CSSPageDescriptorsImpl, "set_bleed"),
    };

    pub const call_item = CSSStyleDeclaration.call_item;

    pub const get_length = CSSStyleDeclaration.get_length;

    /// Named property getter for CSS property access
    /// Maps style.color, style.backgroundColor to getPropertyValue()
    /// Per CSS OM spec §6.6.1
    pub fn call_namedItem(instance: *runtime.Instance, name: runtime.DOMString) anyerror!?runtime.DOMString {
        return CSSPageDescriptorsImpl.call_namedItem(instance, name);
    }

    /// Named property setter for CSS property access
    /// Maps style.color = "red" to setProperty()
    /// Per CSS OM spec §6.6.1
    pub fn call_setNamedItem(instance: *runtime.Instance, name: runtime.DOMString, value: runtime.DOMString) anyerror!void {
        return CSSPageDescriptorsImpl.call_setNamedItem(instance, name, value);
    }

    /// Get supported property names for CSS property enumeration
    /// Returns CSS property names that have been set on this declaration
    pub fn getSupportedPropertyNames(instance: *runtime.Instance, allocator: std.mem.Allocator) ![]runtime.DOMString {
        return CSSPageDescriptorsImpl.getSupportedPropertyNames(instance, allocator);
    }
};
