//! Generated from: dom.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const RangeImpl = @import("impls").Range;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const AbstractRange = @import("interfaces").AbstractRange;
const DocumentFragment = @import("interfaces").DocumentFragment;
const DOMString = @import("typedefs").DOMString;
const DOMRect = @import("interfaces").DOMRect;
const TrustedHTMLOrDOMString = @import("typedefs").TrustedHTMLOrDOMString;
const Node = @import("interfaces").Node;
const DOMRectList = @import("interfaces").DOMRectList;

pub const Range = struct {
    pub const Meta = struct {
        pub const name = "Range";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = AbstractRange.State;
        pub const ParentInterface = AbstractRange;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("Range", implemented, .{
            .{ "commonAncestorContainer", "get_commonAncestorContainer", null },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "setStart", "call_setStart", 2 },
            .{ "setEnd", "call_setEnd", 2 },
            .{ "setStartBefore", "call_setStartBefore", 1 },
            .{ "setStartAfter", "call_setStartAfter", 1 },
            .{ "setEndBefore", "call_setEndBefore", 1 },
            .{ "setEndAfter", "call_setEndAfter", 1 },
            .{ "collapse", "call_collapse", 0 },
            .{ "selectNode", "call_selectNode", 1 },
            .{ "selectNodeContents", "call_selectNodeContents", 1 },
            .{ "compareBoundaryPoints", "call_compareBoundaryPoints", 2 },
            .{ "deleteContents", "call_deleteContents", 0 },
            .{ "extractContents", "call_extractContents", 0 },
            .{ "cloneContents", "call_cloneContents", 0 },
            .{ "insertNode", "call_insertNode", 1 },
            .{ "surroundContents", "call_surroundContents", 1 },
            .{ "cloneRange", "call_cloneRange", 0 },
            .{ "detach", "call_detach", 0 },
            .{ "isPointInRange", "call_isPointInRange", 2 },
            .{ "comparePoint", "call_comparePoint", 2 },
            .{ "intersectsNode", "call_intersectsNode", 1 },
            .{ "getClientRects", "call_getClientRects", 0 },
            .{ "getBoundingClientRect", "call_getBoundingClientRect", 0 },
            .{ "createContextualFragment", "call_createContextualFragment", 1 },
            .{ "toString", "serialize", 0 },
        });

        /// Constants binding hints for V8Interface (JS name, getter fn name)
        pub const constants = .{
            .{ "START_TO_START", "get_START_TO_START" },
            .{ "START_TO_END", "get_START_TO_END" },
            .{ "END_TO_END", "get_END_TO_END" },
            .{ "END_TO_START", "get_END_TO_START" },
        };

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "setStart",
            "setEnd",
            "setStartBefore",
            "setStartAfter",
            "setEndBefore",
            "setEndAfter",
            "collapse",
            "selectNode",
            "selectNodeContents",
            "compareBoundaryPoints",
            "deleteContents",
            "extractContents",
            "cloneContents",
            "insertNode",
            "surroundContents",
            "cloneRange",
            "detach",
            "isPointInRange",
            "comparePoint",
            "intersectsNode",
            "getClientRects",
            "getBoundingClientRect",
            "createContextualFragment",
            "toString",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("Range", implemented, .{
            .{ "commonAncestorContainer", "get_commonAncestorContainer", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("Range", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*RangeImpl.InternalState = null,
        },
    );

    // ========================================
    // Constants (static getters)
    // ========================================

    /// WebIDL constant: const unsigned short START_TO_START = 0;
    pub fn get_START_TO_START() u16 {
        return 0;
    }

    /// WebIDL constant: const unsigned short START_TO_END = 1;
    pub fn get_START_TO_END() u16 {
        return 1;
    }

    /// WebIDL constant: const unsigned short END_TO_END = 2;
    pub fn get_END_TO_END() u16 {
        return 2;
    }

    /// WebIDL constant: const unsigned short END_TO_START = 3;
    pub fn get_END_TO_START() u16 {
        return 3;
    }

    const delegates = .{
        .get_END_TO_END = &get_END_TO_END,
        .get_END_TO_START = &get_END_TO_START,
        .get_START_TO_END = &get_START_TO_END,
        .get_START_TO_START = &get_START_TO_START,
        .get_commonAncestorContainer = if (implemented.get_commonAncestorContainer) &get_commonAncestorContainer else null,

        .call_cloneContents = if (implemented.call_cloneContents) &call_cloneContents else null,
        .call_cloneRange = if (implemented.call_cloneRange) &call_cloneRange else null,
        .call_collapse = if (implemented.call_collapse) &call_collapse else null,
        .call_compareBoundaryPoints = if (implemented.call_compareBoundaryPoints) &call_compareBoundaryPoints else null,
        .call_comparePoint = if (implemented.call_comparePoint) &call_comparePoint else null,
        .call_createContextualFragment = if (implemented.call_createContextualFragment) &call_createContextualFragment else null,
        .call_deleteContents = if (implemented.call_deleteContents) &call_deleteContents else null,
        .call_detach = if (implemented.call_detach) &call_detach else null,
        .call_extractContents = if (implemented.call_extractContents) &call_extractContents else null,
        .call_getBoundingClientRect = if (implemented.call_getBoundingClientRect) &call_getBoundingClientRect else null,
        .call_getClientRects = if (implemented.call_getClientRects) &call_getClientRects else null,
        .call_insertNode = if (implemented.call_insertNode) &call_insertNode else null,
        .call_intersectsNode = if (implemented.call_intersectsNode) &call_intersectsNode else null,
        .call_isPointInRange = if (implemented.call_isPointInRange) &call_isPointInRange else null,
        .call_selectNode = if (implemented.call_selectNode) &call_selectNode else null,
        .call_selectNodeContents = if (implemented.call_selectNodeContents) &call_selectNodeContents else null,
        .call_setEnd = if (implemented.call_setEnd) &call_setEnd else null,
        .call_setEndAfter = if (implemented.call_setEndAfter) &call_setEndAfter else null,
        .call_setEndBefore = if (implemented.call_setEndBefore) &call_setEndBefore else null,
        .call_setStart = if (implemented.call_setStart) &call_setStart else null,
        .call_setStartAfter = if (implemented.call_setStartAfter) &call_setStartAfter else null,
        .call_setStartBefore = if (implemented.call_setStartBefore) &call_setStartBefore else null,
        .call_surroundContents = if (implemented.call_surroundContents) &call_surroundContents else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("Range has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(RangeImpl, "init") and @hasDecl(RangeImpl, "initOwn")) @compileError("RangeImpl defines both init and initOwn");
        if (comptime @hasDecl(RangeImpl, "init")) return RangeImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(RangeImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try RangeImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(RangeImpl, "init")) return false;
        if (comptime @hasDecl(RangeImpl, "construction_args")) {
            inline for (RangeImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(RangeImpl, "deinit") and @hasDecl(RangeImpl, "deinitOwn")) @compileError("RangeImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(RangeImpl, "deinit")) return RangeImpl.deinit(instance);
        if (comptime @hasDecl(RangeImpl, "deinitOwn")) RangeImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "Range")) {
            if (comptime @hasDecl(impls.Range, "installHooks")) impls.Range.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 0;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("RangeImpl declares no call_constructor: Range's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(RangeImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try RangeImpl.call_constructor(instance);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try RangeImpl.call_constructor(ctx);
        }
    }

    pub fn get_commonAncestorContainer(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_commonAncestorContainer) @compileError("RangeImpl declares no get_commonAncestorContainer: Range.commonAncestorContainer is not implemented");
        return try RangeImpl.get_commonAncestorContainer(instance);
    }

    pub fn call_getClientRects(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.call_getClientRects) @compileError("RangeImpl declares no call_getClientRects: Range.getClientRects is not implemented");
        return try RangeImpl.call_getClientRects(instance);
    }

    pub fn call_setEnd(instance: *runtime.Instance, node: *runtime.Instance, offset: u32) anyerror!void {
        if (comptime !implemented.call_setEnd) @compileError("RangeImpl declares no call_setEnd: Range.setEnd is not implemented");

        return try RangeImpl.call_setEnd(instance, node, offset);
    }

    pub fn call_setStartBefore(instance: *runtime.Instance, node: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_setStartBefore) @compileError("RangeImpl declares no call_setStartBefore: Range.setStartBefore is not implemented");

        return try RangeImpl.call_setStartBefore(instance, node);
    }

    pub fn call_setEndAfter(instance: *runtime.Instance, node: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_setEndAfter) @compileError("RangeImpl declares no call_setEndAfter: Range.setEndAfter is not implemented");

        return try RangeImpl.call_setEndAfter(instance, node);
    }

    pub fn call_selectNodeContents(instance: *runtime.Instance, node: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_selectNodeContents) @compileError("RangeImpl declares no call_selectNodeContents: Range.selectNodeContents is not implemented");

        return try RangeImpl.call_selectNodeContents(instance, node);
    }

    /// Extended attributes: [NewObject]
    pub fn call_getBoundingClientRect(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.call_getBoundingClientRect) @compileError("RangeImpl declares no call_getBoundingClientRect: Range.getBoundingClientRect is not implemented");
        // [NewObject] - Caller owns the returned object
        return try RangeImpl.call_getBoundingClientRect(instance);
    }

    /// Extended attributes: [CEReactions]
    pub fn call_insertNode(instance: *runtime.Instance, node: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_insertNode) @compileError("RangeImpl declares no call_insertNode: Range.insertNode is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        return try RangeImpl.call_insertNode(instance, node);
    }

    pub fn call_stringifier(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.call_stringifier) @compileError("RangeImpl declares no call_stringifier: Range.stringifier is not implemented");
        return try RangeImpl.call_stringifier(instance);
    }

    /// Extended attributes: [CEReactions], [NewObject]
    pub fn call_cloneContents(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.call_cloneContents) @compileError("RangeImpl declares no call_cloneContents: Range.cloneContents is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        // [NewObject] - Caller owns the returned object
        const result = RangeImpl.call_cloneContents(instance) catch |err| {
            runtime.CEReactions.end(ce_scope);
            return err;
        };
        // A result the reactions freed (its realm ended) is not returned.
        const result_generation = runtime.SlabAllocator.generationOf(result);
        runtime.CEReactions.end(ce_scope);
        if (runtime.SlabAllocator.generationOf(result) != result_generation) return error.InvalidStateError;
        return result;
    }

    /// Extended attributes: [CEReactions], [NewObject]
    pub fn call_createContextualFragment(instance: *runtime.Instance, string: TrustedHTMLOrDOMString) anyerror!*runtime.Instance {
        if (comptime !implemented.call_createContextualFragment) @compileError("RangeImpl declares no call_createContextualFragment: Range.createContextualFragment is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        // [NewObject] - Caller owns the returned object

        const result = RangeImpl.call_createContextualFragment(instance, string) catch |err| {
            runtime.CEReactions.end(ce_scope);
            return err;
        };
        // A result the reactions freed (its realm ended) is not returned.
        const result_generation = runtime.SlabAllocator.generationOf(result);
        runtime.CEReactions.end(ce_scope);
        if (runtime.SlabAllocator.generationOf(result) != result_generation) return error.InvalidStateError;
        return result;
    }

    pub fn call_setStartAfter(instance: *runtime.Instance, node: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_setStartAfter) @compileError("RangeImpl declares no call_setStartAfter: Range.setStartAfter is not implemented");

        return try RangeImpl.call_setStartAfter(instance, node);
    }

    /// Extended attributes: [CEReactions]
    pub fn call_surroundContents(instance: *runtime.Instance, newParent: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_surroundContents) @compileError("RangeImpl declares no call_surroundContents: Range.surroundContents is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        return try RangeImpl.call_surroundContents(instance, newParent);
    }

    /// Extended attributes: [CEReactions]
    pub fn call_deleteContents(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_deleteContents) @compileError("RangeImpl declares no call_deleteContents: Range.deleteContents is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        defer runtime.CEReactions.end(ce_scope);

        return try RangeImpl.call_deleteContents(instance);
    }

    pub fn call_selectNode(instance: *runtime.Instance, node: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_selectNode) @compileError("RangeImpl declares no call_selectNode: Range.selectNode is not implemented");

        return try RangeImpl.call_selectNode(instance, node);
    }

    /// Extended attributes: [CEReactions], [NewObject]
    pub fn call_extractContents(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.call_extractContents) @compileError("RangeImpl declares no call_extractContents: Range.extractContents is not implemented");
        // [CEReactions] - Trigger Custom Element lifecycle callbacks
        const ce_scope = runtime.CEReactions.begin(instance);
        // [NewObject] - Caller owns the returned object
        const result = RangeImpl.call_extractContents(instance) catch |err| {
            runtime.CEReactions.end(ce_scope);
            return err;
        };
        // A result the reactions freed (its realm ended) is not returned.
        const result_generation = runtime.SlabAllocator.generationOf(result);
        runtime.CEReactions.end(ce_scope);
        if (runtime.SlabAllocator.generationOf(result) != result_generation) return error.InvalidStateError;
        return result;
    }

    pub fn call_intersectsNode(instance: *runtime.Instance, node: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.call_intersectsNode) @compileError("RangeImpl declares no call_intersectsNode: Range.intersectsNode is not implemented");

        return try RangeImpl.call_intersectsNode(instance, node);
    }

    pub fn call_setStart(instance: *runtime.Instance, node: *runtime.Instance, offset: u32) anyerror!void {
        if (comptime !implemented.call_setStart) @compileError("RangeImpl declares no call_setStart: Range.setStart is not implemented");

        return try RangeImpl.call_setStart(instance, node, offset);
    }

    pub fn call_collapse(instance: *runtime.Instance, toStart: webidl.Opt(bool)) anyerror!void {
        if (comptime !implemented.call_collapse) @compileError("RangeImpl declares no call_collapse: Range.collapse is not implemented");

        return try RangeImpl.call_collapse(instance, toStart);
    }

    pub fn call_detach(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_detach) @compileError("RangeImpl declares no call_detach: Range.detach is not implemented");
        return try RangeImpl.call_detach(instance);
    }

    pub fn call_isPointInRange(instance: *runtime.Instance, node: *runtime.Instance, offset: u32) anyerror!bool {
        if (comptime !implemented.call_isPointInRange) @compileError("RangeImpl declares no call_isPointInRange: Range.isPointInRange is not implemented");

        return try RangeImpl.call_isPointInRange(instance, node, offset);
    }

    pub fn call_setEndBefore(instance: *runtime.Instance, node: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_setEndBefore) @compileError("RangeImpl declares no call_setEndBefore: Range.setEndBefore is not implemented");

        return try RangeImpl.call_setEndBefore(instance, node);
    }

    pub fn call_comparePoint(instance: *runtime.Instance, node: *runtime.Instance, offset: u32) anyerror!i16 {
        if (comptime !implemented.call_comparePoint) @compileError("RangeImpl declares no call_comparePoint: Range.comparePoint is not implemented");

        return try RangeImpl.call_comparePoint(instance, node, offset);
    }

    pub fn call_compareBoundaryPoints(instance: *runtime.Instance, how: u16, sourceRange: *runtime.Instance) anyerror!i16 {
        if (comptime !implemented.call_compareBoundaryPoints) @compileError("RangeImpl declares no call_compareBoundaryPoints: Range.compareBoundaryPoints is not implemented");

        return try RangeImpl.call_compareBoundaryPoints(instance, how, sourceRange);
    }

    /// Extended attributes: [NewObject]
    pub fn call_cloneRange(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.call_cloneRange) @compileError("RangeImpl declares no call_cloneRange: Range.cloneRange is not implemented");
        // [NewObject] - Caller owns the returned object
        return try RangeImpl.call_cloneRange(instance);
    }

    /// WebIDL interface types: the interface each interface-typed argument
    /// and attribute value converts to - a TypeError unless the value implements
    /// it (function, argument index - an attribute setter's value is 0 -,
    /// interface; a nullable, sequence or record value by its elements').
    pub const interface_arguments = .{
        .{ "call_setEnd", 0, "Node" },
        .{ "call_setStartBefore", 0, "Node" },
        .{ "call_setEndAfter", 0, "Node" },
        .{ "call_selectNodeContents", 0, "Node" },
        .{ "call_insertNode", 0, "Node" },
        .{ "call_setStartAfter", 0, "Node" },
        .{ "call_surroundContents", 0, "Node" },
        .{ "call_selectNode", 0, "Node" },
        .{ "call_intersectsNode", 0, "Node" },
        .{ "call_setStart", 0, "Node" },
        .{ "call_isPointInRange", 0, "Node" },
        .{ "call_setEndBefore", 0, "Node" },
        .{ "call_comparePoint", 0, "Node" },
        .{ "call_compareBoundaryPoints", 1, "Range" },
    };

    /// WebIDL [NewObject] operations: a new platform object per call, which
    /// the binding frees itself when it cannot wrap it.
    pub const new_object_operations = .{
        "call_getBoundingClientRect",
        "call_cloneContents",
        "call_createContextualFragment",
        "call_extractContents",
        "call_cloneRange",
    };

    /// HTML [CEReactions]: the functions that run a custom element reactions
    /// bracket - the binding dispatches each in a catch scope, where
    /// engine.withPendingExceptionSetAside sets aside what the member leaves
    /// pending.
    pub const ce_reactions = .{
        "call_insertNode",
        "call_cloneContents",
        "call_createContextualFragment",
        "call_surroundContents",
        "call_deleteContents",
        "call_extractContents",
    };

    /// Stringifier delegate - toString() implementation
    /// Per WebIDL spec: https://webidl.spec.whatwg.org/#es-stringifier
    pub fn serialize(instance: *runtime.Instance) anyerror!runtime.USVString {
        if (comptime !implemented.serialize) @compileError("RangeImpl declares no serialize: Range.toString is not implemented");
        return try RangeImpl.serialize(instance);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_commonAncestorContainer = @hasDecl(RangeImpl, "get_commonAncestorContainer"),
        .call_getClientRects = false, // RangeImpl.call_getClientRects is a NotImplemented stub
        .call_setEnd = @hasDecl(RangeImpl, "call_setEnd"),
        .call_setStartBefore = @hasDecl(RangeImpl, "call_setStartBefore"),
        .call_setEndAfter = @hasDecl(RangeImpl, "call_setEndAfter"),
        .call_selectNodeContents = @hasDecl(RangeImpl, "call_selectNodeContents"),
        .call_getBoundingClientRect = false, // RangeImpl.call_getBoundingClientRect is a NotImplemented stub
        .call_insertNode = @hasDecl(RangeImpl, "call_insertNode"),
        .call_cloneContents = @hasDecl(RangeImpl, "call_cloneContents"),
        .call_createContextualFragment = @hasDecl(RangeImpl, "call_createContextualFragment"),
        .call_setStartAfter = @hasDecl(RangeImpl, "call_setStartAfter"),
        .call_surroundContents = @hasDecl(RangeImpl, "call_surroundContents"),
        .call_deleteContents = @hasDecl(RangeImpl, "call_deleteContents"),
        .call_selectNode = @hasDecl(RangeImpl, "call_selectNode"),
        .call_extractContents = @hasDecl(RangeImpl, "call_extractContents"),
        .call_intersectsNode = @hasDecl(RangeImpl, "call_intersectsNode"),
        .call_setStart = @hasDecl(RangeImpl, "call_setStart"),
        .call_collapse = @hasDecl(RangeImpl, "call_collapse"),
        .call_detach = @hasDecl(RangeImpl, "call_detach"),
        .call_isPointInRange = @hasDecl(RangeImpl, "call_isPointInRange"),
        .call_setEndBefore = @hasDecl(RangeImpl, "call_setEndBefore"),
        .call_comparePoint = @hasDecl(RangeImpl, "call_comparePoint"),
        .call_compareBoundaryPoints = @hasDecl(RangeImpl, "call_compareBoundaryPoints"),
        .call_cloneRange = @hasDecl(RangeImpl, "call_cloneRange"),
        .serialize = @hasDecl(RangeImpl, "serialize"),
        .call_constructor = @hasDecl(RangeImpl, "call_constructor"),
    };
};
