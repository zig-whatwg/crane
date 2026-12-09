//! Generated from: selection-api.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const SelectionImpl = @import("impls").Selection;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const Node = @import("interfaces").Node;
const GetComposedRangesOptions = @import("dictionaries").GetComposedRangesOptions;
const Range = @import("interfaces").Range;
const DOMString = @import("typedefs").DOMString;
const StaticRange = @import("interfaces").StaticRange;

pub const Selection = struct {
    pub const Meta = struct {
        pub const name = "Selection";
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
        pub const properties = webidl.exposure.attributes("Selection", implemented, .{
            .{ "anchorNode", "get_anchorNode", null },
            .{ "anchorOffset", "get_anchorOffset", null },
            .{ "focusNode", "get_focusNode", null },
            .{ "focusOffset", "get_focusOffset", null },
            .{ "isCollapsed", "get_isCollapsed", null },
            .{ "rangeCount", "get_rangeCount", null },
            .{ "type", "get_type", null },
            .{ "direction", "get_direction", null },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "getRangeAt", "call_getRangeAt", 1 },
            .{ "addRange", "call_addRange", 1 },
            .{ "removeRange", "call_removeRange", 1 },
            .{ "removeAllRanges", "call_removeAllRanges", 0 },
            .{ "empty", "call_empty", 0 },
            .{ "getComposedRanges", "call_getComposedRanges", 0 },
            .{ "collapse", "call_collapse", 1 },
            .{ "setPosition", "call_setPosition", 1 },
            .{ "collapseToStart", "call_collapseToStart", 0 },
            .{ "collapseToEnd", "call_collapseToEnd", 0 },
            .{ "extend", "call_extend", 1 },
            .{ "setBaseAndExtent", "call_setBaseAndExtent", 4 },
            .{ "selectAllChildren", "call_selectAllChildren", 1 },
            .{ "modify", "call_modify", 0 },
            .{ "deleteFromDocument", "call_deleteFromDocument", 0 },
            .{ "containsNode", "call_containsNode", 1 },
            .{ "toString", "serialize", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "getRangeAt",
            "addRange",
            "removeRange",
            "removeAllRanges",
            "empty",
            "getComposedRanges",
            "collapse",
            "setPosition",
            "collapseToStart",
            "collapseToEnd",
            "extend",
            "setBaseAndExtent",
            "selectAllChildren",
            "modify",
            "deleteFromDocument",
            "containsNode",
            "toString",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("Selection", implemented, .{
            .{ "anchorNode", "get_anchorNode", null },
            .{ "anchorOffset", "get_anchorOffset", null },
            .{ "focusNode", "get_focusNode", null },
            .{ "focusOffset", "get_focusOffset", null },
            .{ "isCollapsed", "get_isCollapsed", null },
            .{ "rangeCount", "get_rangeCount", null },
            .{ "type", "get_type", null },
            .{ "direction", "get_direction", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("Selection", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*SelectionImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_anchorNode = if (implemented.get_anchorNode) &get_anchorNode else null,
        .get_anchorOffset = if (implemented.get_anchorOffset) &get_anchorOffset else null,
        .get_direction = if (implemented.get_direction) &get_direction else null,
        .get_focusNode = if (implemented.get_focusNode) &get_focusNode else null,
        .get_focusOffset = if (implemented.get_focusOffset) &get_focusOffset else null,
        .get_isCollapsed = if (implemented.get_isCollapsed) &get_isCollapsed else null,
        .get_rangeCount = if (implemented.get_rangeCount) &get_rangeCount else null,
        .get_type = if (implemented.get_type) &get_type else null,

        .call_addRange = if (implemented.call_addRange) &call_addRange else null,
        .call_collapse = if (implemented.call_collapse) &call_collapse else null,
        .call_collapseToEnd = if (implemented.call_collapseToEnd) &call_collapseToEnd else null,
        .call_collapseToStart = if (implemented.call_collapseToStart) &call_collapseToStart else null,
        .call_containsNode = if (implemented.call_containsNode) &call_containsNode else null,
        .call_deleteFromDocument = if (implemented.call_deleteFromDocument) &call_deleteFromDocument else null,
        .call_empty = if (implemented.call_empty) &call_empty else null,
        .call_extend = if (implemented.call_extend) &call_extend else null,
        .call_getComposedRanges = if (implemented.call_getComposedRanges) &call_getComposedRanges else null,
        .call_getRangeAt = if (implemented.call_getRangeAt) &call_getRangeAt else null,
        .call_modify = if (implemented.call_modify) &call_modify else null,
        .call_removeAllRanges = if (implemented.call_removeAllRanges) &call_removeAllRanges else null,
        .call_removeRange = if (implemented.call_removeRange) &call_removeRange else null,
        .call_selectAllChildren = if (implemented.call_selectAllChildren) &call_selectAllChildren else null,
        .call_setBaseAndExtent = if (implemented.call_setBaseAndExtent) &call_setBaseAndExtent else null,
        .call_setPosition = if (implemented.call_setPosition) &call_setPosition else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("Selection has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(SelectionImpl, "init") and @hasDecl(SelectionImpl, "initOwn")) @compileError("SelectionImpl defines both init and initOwn");
        if (comptime @hasDecl(SelectionImpl, "init")) return SelectionImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(SelectionImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try SelectionImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(SelectionImpl, "init")) return false;
        if (comptime @hasDecl(SelectionImpl, "construction_args")) {
            inline for (SelectionImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(SelectionImpl, "deinit") and @hasDecl(SelectionImpl, "deinitOwn")) @compileError("SelectionImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(SelectionImpl, "deinit")) return SelectionImpl.deinit(instance);
        if (comptime @hasDecl(SelectionImpl, "deinitOwn")) SelectionImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "Selection")) {
            if (comptime @hasDecl(impls.Selection, "installHooks")) impls.Selection.installHooks();
        }
    }

    pub fn get_anchorNode(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_anchorNode) @compileError("SelectionImpl declares no get_anchorNode: Selection.anchorNode is not implemented");
        return try SelectionImpl.get_anchorNode(instance);
    }

    pub fn get_anchorOffset(instance: *runtime.Instance) anyerror!u32 {
        if (comptime !implemented.get_anchorOffset) @compileError("SelectionImpl declares no get_anchorOffset: Selection.anchorOffset is not implemented");
        return try SelectionImpl.get_anchorOffset(instance);
    }

    pub fn get_focusNode(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_focusNode) @compileError("SelectionImpl declares no get_focusNode: Selection.focusNode is not implemented");
        return try SelectionImpl.get_focusNode(instance);
    }

    pub fn get_focusOffset(instance: *runtime.Instance) anyerror!u32 {
        if (comptime !implemented.get_focusOffset) @compileError("SelectionImpl declares no get_focusOffset: Selection.focusOffset is not implemented");
        return try SelectionImpl.get_focusOffset(instance);
    }

    pub fn get_isCollapsed(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_isCollapsed) @compileError("SelectionImpl declares no get_isCollapsed: Selection.isCollapsed is not implemented");
        return try SelectionImpl.get_isCollapsed(instance);
    }

    pub fn get_rangeCount(instance: *runtime.Instance) anyerror!u32 {
        if (comptime !implemented.get_rangeCount) @compileError("SelectionImpl declares no get_rangeCount: Selection.rangeCount is not implemented");
        return try SelectionImpl.get_rangeCount(instance);
    }

    pub fn get_type(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_type) @compileError("SelectionImpl declares no get_type: Selection.type is not implemented");
        return try SelectionImpl.get_type(instance);
    }

    pub fn get_direction(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_direction) @compileError("SelectionImpl declares no get_direction: Selection.direction is not implemented");
        return try SelectionImpl.get_direction(instance);
    }

    pub fn call_setBaseAndExtent(instance: *runtime.Instance, anchorNode: *runtime.Instance, anchorOffset: u32, focusNode: *runtime.Instance, focusOffset: u32) anyerror!void {
        if (comptime !implemented.call_setBaseAndExtent) @compileError("SelectionImpl declares no call_setBaseAndExtent: Selection.setBaseAndExtent is not implemented");

        return try SelectionImpl.call_setBaseAndExtent(instance, anchorNode, anchorOffset, focusNode, focusOffset);
    }

    pub fn call_modify(instance: *runtime.Instance, alter: webidl.Opt(runtime.DOMString), direction: webidl.Opt(runtime.DOMString), granularity: webidl.Opt(runtime.DOMString)) anyerror!void {
        if (comptime !implemented.call_modify) @compileError("SelectionImpl declares no call_modify: Selection.modify is not implemented");

        return try SelectionImpl.call_modify(instance, alter, direction, granularity);
    }

    pub fn call_setPosition(instance: *runtime.Instance, node: ?*runtime.Instance, offset: webidl.Opt(u32)) anyerror!void {
        if (comptime !implemented.call_setPosition) @compileError("SelectionImpl declares no call_setPosition: Selection.setPosition is not implemented");

        return try SelectionImpl.call_setPosition(instance, node, offset);
    }

    pub fn call_addRange(instance: *runtime.Instance, range: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_addRange) @compileError("SelectionImpl declares no call_addRange: Selection.addRange is not implemented");

        return try SelectionImpl.call_addRange(instance, range);
    }

    pub fn call_getComposedRanges(instance: *runtime.Instance, options: webidl.Opt(GetComposedRangesOptions)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_getComposedRanges) @compileError("SelectionImpl declares no call_getComposedRanges: Selection.getComposedRanges is not implemented");

        return try SelectionImpl.call_getComposedRanges(instance, options);
    }

    pub fn call_stringifier(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.call_stringifier) @compileError("SelectionImpl declares no call_stringifier: Selection.stringifier is not implemented");
        return try SelectionImpl.call_stringifier(instance);
    }

    pub fn call_extend(instance: *runtime.Instance, node: *runtime.Instance, offset: webidl.Opt(u32)) anyerror!void {
        if (comptime !implemented.call_extend) @compileError("SelectionImpl declares no call_extend: Selection.extend is not implemented");

        return try SelectionImpl.call_extend(instance, node, offset);
    }

    pub fn call_empty(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_empty) @compileError("SelectionImpl declares no call_empty: Selection.empty is not implemented");
        return try SelectionImpl.call_empty(instance);
    }

    pub fn call_getRangeAt(instance: *runtime.Instance, index: u32) anyerror!*runtime.Instance {
        if (comptime !implemented.call_getRangeAt) @compileError("SelectionImpl declares no call_getRangeAt: Selection.getRangeAt is not implemented");

        return try SelectionImpl.call_getRangeAt(instance, index);
    }

    pub fn call_selectAllChildren(instance: *runtime.Instance, node: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_selectAllChildren) @compileError("SelectionImpl declares no call_selectAllChildren: Selection.selectAllChildren is not implemented");

        return try SelectionImpl.call_selectAllChildren(instance, node);
    }

    /// Extended attributes: [CEReactions]
    pub fn call_deleteFromDocument(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_deleteFromDocument) @compileError("SelectionImpl declares no call_deleteFromDocument: Selection.deleteFromDocument is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        return try SelectionImpl.call_deleteFromDocument(instance);
    }

    pub fn call_containsNode(instance: *runtime.Instance, node: *runtime.Instance, allowPartialContainment: webidl.Opt(bool)) anyerror!bool {
        if (comptime !implemented.call_containsNode) @compileError("SelectionImpl declares no call_containsNode: Selection.containsNode is not implemented");

        return try SelectionImpl.call_containsNode(instance, node, allowPartialContainment);
    }

    pub fn call_collapseToEnd(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_collapseToEnd) @compileError("SelectionImpl declares no call_collapseToEnd: Selection.collapseToEnd is not implemented");
        return try SelectionImpl.call_collapseToEnd(instance);
    }

    pub fn call_collapseToStart(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_collapseToStart) @compileError("SelectionImpl declares no call_collapseToStart: Selection.collapseToStart is not implemented");
        return try SelectionImpl.call_collapseToStart(instance);
    }

    pub fn call_collapse(instance: *runtime.Instance, node: ?*runtime.Instance, offset: webidl.Opt(u32)) anyerror!void {
        if (comptime !implemented.call_collapse) @compileError("SelectionImpl declares no call_collapse: Selection.collapse is not implemented");

        return try SelectionImpl.call_collapse(instance, node, offset);
    }

    pub fn call_removeRange(instance: *runtime.Instance, range: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_removeRange) @compileError("SelectionImpl declares no call_removeRange: Selection.removeRange is not implemented");

        return try SelectionImpl.call_removeRange(instance, range);
    }

    pub fn call_removeAllRanges(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_removeAllRanges) @compileError("SelectionImpl declares no call_removeAllRanges: Selection.removeAllRanges is not implemented");
        return try SelectionImpl.call_removeAllRanges(instance);
    }

    /// WebIDL interface types: the interface each interface-typed argument
    /// and attribute value converts to - a TypeError unless the value implements
    /// it (function, argument index - an attribute setter's value is 0 -,
    /// interface; a nullable, sequence or record value by its elements').
    pub const interface_arguments = .{
        .{ "call_setBaseAndExtent", 0, "Node" },
        .{ "call_setBaseAndExtent", 2, "Node" },
        .{ "call_setPosition", 0, "Node" },
        .{ "call_addRange", 0, "Range" },
        .{ "call_extend", 0, "Node" },
        .{ "call_selectAllChildren", 0, "Node" },
        .{ "call_containsNode", 0, "Node" },
        .{ "call_collapse", 0, "Node" },
        .{ "call_removeRange", 0, "Range" },
    };

    /// HTML [CEReactions]: the functions that run a custom element reactions
    /// bracket - the binding dispatches each in a catch scope, where
    /// engine.withPendingExceptionSetAside sets aside what the member leaves
    /// pending.
    pub const ce_reactions = .{
        "call_deleteFromDocument",
    };

    /// Stringifier delegate - toString() implementation
    /// Per WebIDL spec: https://webidl.spec.whatwg.org/#es-stringifier
    pub fn serialize(instance: *runtime.Instance) anyerror!runtime.USVString {
        if (comptime !implemented.serialize) @compileError("SelectionImpl declares no serialize: Selection.toString is not implemented");
        return try SelectionImpl.serialize(instance);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_anchorNode = @hasDecl(SelectionImpl, "get_anchorNode"),
        .get_anchorOffset = @hasDecl(SelectionImpl, "get_anchorOffset"),
        .get_focusNode = @hasDecl(SelectionImpl, "get_focusNode"),
        .get_focusOffset = @hasDecl(SelectionImpl, "get_focusOffset"),
        .get_isCollapsed = @hasDecl(SelectionImpl, "get_isCollapsed"),
        .get_rangeCount = @hasDecl(SelectionImpl, "get_rangeCount"),
        .get_type = @hasDecl(SelectionImpl, "get_type"),
        .get_direction = @hasDecl(SelectionImpl, "get_direction"),
        .call_setBaseAndExtent = @hasDecl(SelectionImpl, "call_setBaseAndExtent"),
        .call_modify = @hasDecl(SelectionImpl, "call_modify"),
        .call_setPosition = @hasDecl(SelectionImpl, "call_setPosition"),
        .call_addRange = @hasDecl(SelectionImpl, "call_addRange"),
        .call_getComposedRanges = @hasDecl(SelectionImpl, "call_getComposedRanges"),
        .call_extend = @hasDecl(SelectionImpl, "call_extend"),
        .call_empty = @hasDecl(SelectionImpl, "call_empty"),
        .call_getRangeAt = @hasDecl(SelectionImpl, "call_getRangeAt"),
        .call_selectAllChildren = @hasDecl(SelectionImpl, "call_selectAllChildren"),
        .call_deleteFromDocument = @hasDecl(SelectionImpl, "call_deleteFromDocument"),
        .call_containsNode = @hasDecl(SelectionImpl, "call_containsNode"),
        .call_collapseToEnd = @hasDecl(SelectionImpl, "call_collapseToEnd"),
        .call_collapseToStart = @hasDecl(SelectionImpl, "call_collapseToStart"),
        .call_collapse = @hasDecl(SelectionImpl, "call_collapse"),
        .call_removeRange = @hasDecl(SelectionImpl, "call_removeRange"),
        .call_removeAllRanges = @hasDecl(SelectionImpl, "call_removeAllRanges"),
        .serialize = @hasDecl(SelectionImpl, "serialize"),
    };
};
