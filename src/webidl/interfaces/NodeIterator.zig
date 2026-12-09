//! Generated from: dom.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const NodeIteratorImpl = @import("impls").NodeIterator;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const Node = @import("interfaces").Node;
const NodeFilter = @import("interfaces").NodeFilter;

pub const NodeIterator = struct {
    pub const Meta = struct {
        pub const name = "NodeIterator";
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
        pub const properties = webidl.exposure.attributes("NodeIterator", implemented, .{
            .{ "root", "get_root", null },
            .{ "referenceNode", "get_referenceNode", null },
            .{ "pointerBeforeReferenceNode", "get_pointerBeforeReferenceNode", null },
            .{ "whatToShow", "get_whatToShow", null },
            .{ "filter", "get_filter", null },
        });

        /// [SameObject] attributes whose child the owner keeps (in its State, its rare
        /// data or its impl): the binding ties the child's wrapper to the owner's.
        pub const same_object_attributes = .{
            "root",
        };

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "nextNode", "call_nextNode", 0 },
            .{ "previousNode", "call_previousNode", 0 },
            .{ "detach", "call_detach", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "nextNode",
            "previousNode",
            "detach",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("NodeIterator", implemented, .{
            .{ "root", "get_root", null },
            .{ "referenceNode", "get_referenceNode", null },
            .{ "pointerBeforeReferenceNode", "get_pointerBeforeReferenceNode", null },
            .{ "whatToShow", "get_whatToShow", null },
            .{ "filter", "get_filter", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("NodeIterator", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            cached_root: ?*runtime.Instance = null,
            _internal: ?*NodeIteratorImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_filter = if (implemented.get_filter) &get_filter else null,
        .get_pointerBeforeReferenceNode = if (implemented.get_pointerBeforeReferenceNode) &get_pointerBeforeReferenceNode else null,
        .get_referenceNode = if (implemented.get_referenceNode) &get_referenceNode else null,
        .get_root = if (implemented.get_root) &get_root else null,
        .get_whatToShow = if (implemented.get_whatToShow) &get_whatToShow else null,

        .call_detach = if (implemented.call_detach) &call_detach else null,
        .call_nextNode = if (implemented.call_nextNode) &call_nextNode else null,
        .call_previousNode = if (implemented.call_previousNode) &call_previousNode else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("NodeIterator has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(NodeIteratorImpl, "init") and @hasDecl(NodeIteratorImpl, "initOwn")) @compileError("NodeIteratorImpl defines both init and initOwn");
        if (comptime @hasDecl(NodeIteratorImpl, "init")) return NodeIteratorImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(NodeIteratorImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try NodeIteratorImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(NodeIteratorImpl, "init")) return false;
        if (comptime @hasDecl(NodeIteratorImpl, "construction_args")) {
            inline for (NodeIteratorImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(NodeIteratorImpl, "deinit") and @hasDecl(NodeIteratorImpl, "deinitOwn")) @compileError("NodeIteratorImpl defines both deinit and deinitOwn");
        @import("dom").same_object_cache.end(State, instance);
        if (comptime @hasDecl(NodeIteratorImpl, "deinit")) return NodeIteratorImpl.deinit(instance);
        if (comptime @hasDecl(NodeIteratorImpl, "deinitOwn")) NodeIteratorImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "NodeIterator")) {
            if (comptime @hasDecl(impls.NodeIterator, "installHooks")) impls.NodeIterator.installHooks();
        }
    }

    /// Extended attributes: [SameObject]
    pub fn get_root(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_root) @compileError("NodeIteratorImpl declares no get_root: NodeIterator.root is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_root) |cached| {
            return cached;
        }
        const value = try NodeIteratorImpl.get_root(instance);
        try @import("dom").same_object_cache.made(instance, value, "root", .impl_keeps);
        state.own.cached_root = value;
        return value;
    }

    pub fn get_referenceNode(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_referenceNode) @compileError("NodeIteratorImpl declares no get_referenceNode: NodeIterator.referenceNode is not implemented");
        return try NodeIteratorImpl.get_referenceNode(instance);
    }

    pub fn get_pointerBeforeReferenceNode(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_pointerBeforeReferenceNode) @compileError("NodeIteratorImpl declares no get_pointerBeforeReferenceNode: NodeIterator.pointerBeforeReferenceNode is not implemented");
        return try NodeIteratorImpl.get_pointerBeforeReferenceNode(instance);
    }

    pub fn get_whatToShow(instance: *runtime.Instance) anyerror!u32 {
        if (comptime !implemented.get_whatToShow) @compileError("NodeIteratorImpl declares no get_whatToShow: NodeIterator.whatToShow is not implemented");
        return try NodeIteratorImpl.get_whatToShow(instance);
    }

    pub fn get_filter(instance: *runtime.Instance) anyerror!?runtime.JSValue {
        if (comptime !implemented.get_filter) @compileError("NodeIteratorImpl declares no get_filter: NodeIterator.filter is not implemented");
        return try NodeIteratorImpl.get_filter(instance);
    }

    pub fn call_previousNode(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.call_previousNode) @compileError("NodeIteratorImpl declares no call_previousNode: NodeIterator.previousNode is not implemented");
        return try NodeIteratorImpl.call_previousNode(instance);
    }

    pub fn call_detach(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_detach) @compileError("NodeIteratorImpl declares no call_detach: NodeIterator.detach is not implemented");
        return try NodeIteratorImpl.call_detach(instance);
    }

    pub fn call_nextNode(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.call_nextNode) @compileError("NodeIteratorImpl declares no call_nextNode: NodeIterator.nextNode is not implemented");
        return try NodeIteratorImpl.call_nextNode(instance);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_root = @hasDecl(NodeIteratorImpl, "get_root"),
        .get_referenceNode = @hasDecl(NodeIteratorImpl, "get_referenceNode"),
        .get_pointerBeforeReferenceNode = @hasDecl(NodeIteratorImpl, "get_pointerBeforeReferenceNode"),
        .get_whatToShow = @hasDecl(NodeIteratorImpl, "get_whatToShow"),
        .get_filter = @hasDecl(NodeIteratorImpl, "get_filter"),
        .call_previousNode = @hasDecl(NodeIteratorImpl, "call_previousNode"),
        .call_detach = @hasDecl(NodeIteratorImpl, "call_detach"),
        .call_nextNode = @hasDecl(NodeIteratorImpl, "call_nextNode"),
    };
};
