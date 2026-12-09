//! Generated from: css-pseudo.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const CSSPseudoElementImpl = @import("impls").CSSPseudoElement;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const GeometryUtils = @import("mixins").GeometryUtils;
const CSSOMString = @import("typedefs").CSSOMString;
const DOMRectReadOnly = @import("interfaces").DOMRectReadOnly;
const DOMQuad = @import("interfaces").DOMQuad;
const DOMQuadInit = @import("dictionaries").DOMQuadInit;
const DOMPointInit = @import("dictionaries").DOMPointInit;
const GeometryNode = @import("typedefs").GeometryNode;
const ElementOrCSSPseudoElement = @import("typedefs").ElementOrCSSPseudoElement;
const DOMPoint = @import("interfaces").DOMPoint;
const Element = @import("interfaces").Element;
const BoxQuadOptions = @import("dictionaries").BoxQuadOptions;
const ConvertCoordinateOptions = @import("dictionaries").ConvertCoordinateOptions;

pub const CSSPseudoElement = struct {
    pub const Meta = struct {
        pub const name = "CSSPseudoElement";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{
            GeometryUtils,
        };
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("CSSPseudoElement", implemented, .{
            .{ "type", "get_type", null },
            .{ "element", "get_element", null },
            .{ "parent", "get_parent", null },
            .{ "selectorText", "get_selectorText", null },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "pseudo", "call_pseudo", 1 },
            .{ "getBoxQuads", "call_getBoxQuads", 0 },
            .{ "convertQuadFromNode", "call_convertQuadFromNode", 2 },
            .{ "convertRectFromNode", "call_convertRectFromNode", 2 },
            .{ "convertPointFromNode", "call_convertPointFromNode", 2 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "pseudo",
            "getBoxQuads",
            "convertQuadFromNode",
            "convertRectFromNode",
            "convertPointFromNode",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("CSSPseudoElement", implemented, .{
            .{ "type", "get_type", null },
            .{ "element", "get_element", null },
            .{ "parent", "get_parent", null },
            .{ "selectorText", "get_selectorText", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("CSSPseudoElement", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*CSSPseudoElementImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_element = if (implemented.get_element) &get_element else null,
        .get_parent = if (implemented.get_parent) &get_parent else null,
        .get_selectorText = if (implemented.get_selectorText) &get_selectorText else null,
        .get_type = if (implemented.get_type) &get_type else null,

        .call_convertPointFromNode = if (implemented.call_convertPointFromNode) &call_convertPointFromNode else null,
        .call_convertQuadFromNode = if (implemented.call_convertQuadFromNode) &call_convertQuadFromNode else null,
        .call_convertRectFromNode = if (implemented.call_convertRectFromNode) &call_convertRectFromNode else null,
        .call_getBoxQuads = if (implemented.call_getBoxQuads) &call_getBoxQuads else null,
        .call_pseudo = if (implemented.call_pseudo) &call_pseudo else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("CSSPseudoElement has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(CSSPseudoElementImpl, "init") and @hasDecl(CSSPseudoElementImpl, "initOwn")) @compileError("CSSPseudoElementImpl defines both init and initOwn");
        if (comptime @hasDecl(CSSPseudoElementImpl, "init")) return CSSPseudoElementImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(CSSPseudoElementImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try CSSPseudoElementImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(CSSPseudoElementImpl, "init")) return false;
        if (comptime @hasDecl(CSSPseudoElementImpl, "construction_args")) {
            inline for (CSSPseudoElementImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(CSSPseudoElementImpl, "deinit") and @hasDecl(CSSPseudoElementImpl, "deinitOwn")) @compileError("CSSPseudoElementImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(CSSPseudoElementImpl, "deinit")) return CSSPseudoElementImpl.deinit(instance);
        if (comptime @hasDecl(CSSPseudoElementImpl, "deinitOwn")) CSSPseudoElementImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "CSSPseudoElement")) {
            if (comptime @hasDecl(impls.CSSPseudoElement, "installHooks")) impls.CSSPseudoElement.installHooks();
        }
    }

    pub fn get_type(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_type) @compileError("CSSPseudoElementImpl declares no get_type: CSSPseudoElement.type is not implemented");
        return try CSSPseudoElementImpl.get_type(instance);
    }

    pub fn get_element(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_element) @compileError("CSSPseudoElementImpl declares no get_element: CSSPseudoElement.element is not implemented");
        return try CSSPseudoElementImpl.get_element(instance);
    }

    pub fn get_parent(instance: *runtime.Instance) anyerror!ElementOrCSSPseudoElement {
        if (comptime !implemented.get_parent) @compileError("CSSPseudoElementImpl declares no get_parent: CSSPseudoElement.parent is not implemented");
        return try CSSPseudoElementImpl.get_parent(instance);
    }

    pub fn get_selectorText(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_selectorText) @compileError("CSSPseudoElementImpl declares no get_selectorText: CSSPseudoElement.selectorText is not implemented");
        return try CSSPseudoElementImpl.get_selectorText(instance);
    }

    pub const call_convertQuadFromNode = mixins.GeometryUtils.call_convertQuadFromNode;

    pub const call_convertRectFromNode = mixins.GeometryUtils.call_convertRectFromNode;

    pub const call_getBoxQuads = mixins.GeometryUtils.call_getBoxQuads;

    pub fn call_pseudo(instance: *runtime.Instance, @"type": CSSOMString) anyerror!?*runtime.Instance {
        if (comptime !implemented.call_pseudo) @compileError("CSSPseudoElementImpl declares no call_pseudo: CSSPseudoElement.pseudo is not implemented");

        return try CSSPseudoElementImpl.call_pseudo(instance, @"type");
    }

    pub const call_convertPointFromNode = mixins.GeometryUtils.call_convertPointFromNode;

    /// WebIDL interface types: the interface each interface-typed argument
    /// and attribute value converts to - a TypeError unless the value implements
    /// it (function, argument index - an attribute setter's value is 0 -,
    /// interface; a nullable, sequence or record value by its elements').
    pub const interface_arguments = .{
        .{ "call_convertRectFromNode", 0, "DOMRectReadOnly" },
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_type = false, // CSSPseudoElementImpl.get_type is a NotImplemented stub
        .get_element = false, // CSSPseudoElementImpl.get_element is a NotImplemented stub
        .get_parent = false, // CSSPseudoElementImpl.get_parent is a NotImplemented stub
        .get_selectorText = false, // CSSPseudoElementImpl.get_selectorText is a NotImplemented stub
        .call_convertQuadFromNode = mixins.GeometryUtils.implemented.call_convertQuadFromNode,
        .call_convertRectFromNode = mixins.GeometryUtils.implemented.call_convertRectFromNode,
        .call_getBoxQuads = mixins.GeometryUtils.implemented.call_getBoxQuads,
        .call_pseudo = @hasDecl(CSSPseudoElementImpl, "call_pseudo"),
        .call_convertPointFromNode = mixins.GeometryUtils.implemented.call_convertPointFromNode,
    };
};
